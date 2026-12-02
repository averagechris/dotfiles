use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::{Command, Output};

fn run(dir: &Path, program: &str, args: &[&str]) -> String {
    let output = Command::new(program)
        .current_dir(dir)
        .args(args)
        .output()
        .unwrap();
    assert_success(output)
}

fn assert_success(output: Output) -> String {
    assert!(
        output.status.success(),
        "stdout: {}\nstderr: {}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );
    String::from_utf8(output.stdout).unwrap()
}

fn commit(dir: &Path) {
    run(dir, "git", &["add", "."]);
    run(
        dir,
        "git",
        &[
            "-c",
            "user.name=Test",
            "-c",
            "user.email=test@example.invalid",
            "-c",
            "commit.gpgsign=false",
            "-c",
            "core.hooksPath=/dev/null",
            "commit",
            "-qm",
            "Update fixture",
        ],
    );
}

fn update(repo: &Path, check: bool) -> Output {
    let mut command = Command::new(env!("CARGO_BIN_EXE_update-flakes"));
    command
        .current_dir(repo)
        .env("DOTFILES_REPO_ROOT", repo)
        .env("GH_TOKEN", "fixture-local-token")
        .env("TMPDIR", repo.parent().unwrap().join("scratch ?"))
        .arg("--no-manual-packages");
    if check {
        command.arg("--check");
    }
    command.output().unwrap()
}

#[test]
fn github_credentials_are_scoped_to_nix_flake_operations() {
    let temp = tempfile::tempdir().unwrap();
    let repo = temp.path().join("repo");
    let bin = temp.path().join("bin");
    let calls = temp.path().join("calls");
    fs::create_dir_all(repo.join("maintenance")).unwrap();
    fs::create_dir(&bin).unwrap();
    fs::write(repo.join("flake.nix"), "{ outputs = { self }: {}; }").unwrap();
    fs::write(
        repo.join("flake.lock"),
        r#"{"root":"root","nodes":{"root":{"inputs":{"pi":"pi"}},"pi":{"original":{"type":"github","owner":"fixture","repo":"pi"}}}}"#,
    )
    .unwrap();
    fs::write(
        repo.join("maintenance/policy.json"),
        r#"{"canonical_locks":["flake.lock"]}"#,
    )
    .unwrap();
    let scripts = [
        (
            "git",
            r#"#!/bin/sh
test "$*" = 'ls-files --deduplicate -z' || exit 1
test "$NIX_CONFIG" = "$ORIGINAL_NIX_CONFIG" || exit 1
printf 'flake.nix\000flake.lock\000maintenance/policy.json\000'
"#,
        ),
        (
            "gh",
            r#"#!/bin/sh
test "$*" = 'auth token --hostname github.com' || exit 1
printf 'gh\n' >> "$CALLS"
test -z "${GH_TOKEN-}${GITHUB_TOKEN-}" || exit 1
test "$GH_LOGGED_IN" = yes || exit 1
printf 'fixture.keyring-token\n'
"#,
        ),
        (
            "nix",
            r#"#!/bin/sh
test "$NIX_CONFIG" = "$EXPECTED_NIX_CONFIG" || exit 1
case "$*" in *fixture.keyring-token*|*fixture-env-token*) exit 1;; esac
printf '%s %s\n' "$1" "$2" >> "$CALLS"
if test "$2" = metadata; then
    printf '{"locked":{"lastModified":0}}\n'
fi
"#,
        ),
    ];
    for (name, script) in scripts {
        let path = bin.join(name);
        fs::write(&path, script).unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
    }

    let existing = "extra-access-tokens = gitlab.example=existing";
    for (explicit, logged_in, token, invoked_gh) in [
        (None, "yes", Some("fixture.keyring-token"), true),
        (
            Some("fixture-env-token"),
            "yes",
            Some("fixture-env-token"),
            false,
        ),
        (
            Some("fixture-env-token\ninvalid"),
            "yes",
            Some("fixture.keyring-token"),
            true,
        ),
        (None, "no", None, true),
    ] {
        fs::write(&calls, "").unwrap();
        let expected = match token {
            Some(token) => format!("{existing}\nextra-access-tokens = github.com={token}\n"),
            None => existing.to_string(),
        };
        let mut command = Command::new(env!("CARGO_BIN_EXE_update-flakes"));
        command
            .current_dir(&repo)
            .env("DOTFILES_REPO_ROOT", &repo)
            .env("PATH", &bin)
            .env("NIX_CONFIG", existing)
            .env("ORIGINAL_NIX_CONFIG", existing)
            .env("EXPECTED_NIX_CONFIG", expected)
            .env("FLAKE_UPDATE_COOLDOWN_INPUTS", "pi")
            .env("CALLS", &calls)
            .env("GH_LOGGED_IN", logged_in)
            .env_remove("GH_TOKEN")
            .env_remove("GITHUB_TOKEN")
            .args(["--check", "--no-manual-packages"]);
        if let Some(explicit) = explicit {
            command.env("GH_TOKEN", explicit);
        }
        let output = command.output().unwrap();
        for bytes in [&output.stdout, &output.stderr] {
            assert!(!String::from_utf8_lossy(bytes).contains("fixture.keyring-token"));
            assert!(!String::from_utf8_lossy(bytes).contains("fixture-env-token"));
        }
        assert_success(output);
        let gh_call = if invoked_gh { "gh\n" } else { "" };
        assert_eq!(
            fs::read_to_string(&calls).unwrap(),
            format!("{gh_call}flake metadata\nflake update\n")
        );
    }
}

#[test]
#[ignore = "requires Git with relative worktree support and a Nix store"]
fn check_predicts_apply_in_a_relative_worktree() {
    let temp = tempfile::tempdir().unwrap();
    let upstream = temp.path().join("upstream");
    let repo = temp.path().join("repo");
    let worktree = temp.path().join("worktree");
    fs::create_dir(temp.path().join("scratch ?")).unwrap();
    fs::create_dir(&upstream).unwrap();
    fs::write(upstream.join("flake.nix"), "{ outputs = { self }: {}; }").unwrap();
    run(&upstream, "git", &["init", "-q"]);
    commit(&upstream);

    fs::create_dir_all(repo.join("child")).unwrap();
    fs::create_dir(repo.join("maintenance")).unwrap();
    let root_flake = "{ inputs.child.url = \"path:./child\"; outputs = { self, child }: {}; }";
    fs::write(repo.join("flake.nix"), root_flake).unwrap();
    fs::write(
        repo.join("child/flake.nix"),
        format!(
            "{{ inputs.upstream.url = \"git+file://{}\"; outputs = {{ self, upstream }}: {{}}; }}",
            upstream.display()
        ),
    )
    .unwrap();
    fs::write(
        repo.join("maintenance/policy.json"),
        r#"{"canonical_locks": ["child/flake.lock", "flake.lock"]}"#,
    )
    .unwrap();
    run(&repo, "git", &["init", "-q"]);
    for directory in ["child", "."] {
        let reference = format!("path:{}?dir={directory}", repo.display());
        let lock = repo.join(directory).join("flake.lock");
        run(
            &repo,
            "nix",
            &[
                "flake",
                "lock",
                &reference,
                "--output-lock-file",
                lock.to_str().unwrap(),
            ],
        );
    }
    commit(&repo);
    run(
        &repo,
        "git",
        &[
            "worktree",
            "add",
            "--detach",
            "--relative-paths",
            worktree.to_str().unwrap(),
        ],
    );

    let root = worktree.join("flake.lock");
    let child = worktree.join("child/flake.lock");
    let before = [fs::read(&root).unwrap(), fs::read(&child).unwrap()];
    fs::write(upstream.join("extra"), "New upstream revision").unwrap();
    commit(&upstream);
    let revision = run(&upstream, "git", &["rev-parse", "HEAD"]);

    let check = assert_success(update(&worktree, true));
    assert!(
        check.contains("Updates available for child: upstream"),
        "{check}"
    );
    assert!(
        check.contains("Updates available for top-level: upstream"),
        "{check}"
    );
    assert_eq!(
        [fs::read(&root).unwrap(), fs::read(&child).unwrap()],
        before
    );

    // A parent failure must leave both original locks in place.
    fs::write(worktree.join("flake.nix"), "invalid expression").unwrap();
    assert!(!update(&worktree, false).status.success());
    assert_eq!(
        [fs::read(&root).unwrap(), fs::read(&child).unwrap()],
        before
    );
    fs::write(worktree.join("flake.nix"), root_flake).unwrap();

    assert_success(update(&worktree, false));
    for path in [&root, &child] {
        let lock: serde_json::Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
        assert_eq!(lock["nodes"]["upstream"]["locked"]["rev"], revision.trim());
    }
    let check = assert_success(update(&worktree, true));
    assert!(check.contains("child is up to date"), "{check}");
    assert!(check.contains("top-level is up to date"), "{check}");

    fs::remove_file(&child).unwrap();
    let check = assert_success(update(&worktree, true));
    assert!(
        check.contains("Updates available for child: <new lock file>"),
        "{check}"
    );
    assert!(!child.exists());
    assert_success(update(&worktree, false));
    assert!(child.is_file());
}

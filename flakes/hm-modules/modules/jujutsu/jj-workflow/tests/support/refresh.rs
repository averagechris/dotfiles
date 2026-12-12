use super::{bay, home, init_repo};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

fn run(cwd: &Path, program: &str, args: &[&str]) -> String {
    // jj stores repo-level config under XDG_CONFIG_HOME. Use the same one as Bay.
    let h = cwd
        .ancestors()
        .find(|p| p.join("bay/config.toml").is_file())
        .unwrap();
    let out = Command::new(program)
        .current_dir(cwd)
        .env("XDG_CONFIG_HOME", h)
        .env("JJ_USER", "Bay test")
        .env("JJ_EMAIL", "bay@example.invalid")
        .args(args)
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{args:?}: {}",
        String::from_utf8_lossy(&out.stderr)
    );
    String::from_utf8(out.stdout).unwrap()
}

// Local Git transport, no network. Both clones start one commit behind.
fn fixture(name: &str) -> (PathBuf, PathBuf, PathBuf) {
    let h = home(name);
    let src = h.join("source");
    init_repo(&src);
    fs::write(src.join("file"), "old").unwrap();
    run(&src, "jj", &["commit", "-m", "old"]);
    run(&src, "jj", &["bookmark", "create", "main", "-r", "@-"]);
    run(&src, "git", &["symbolic-ref", "HEAD", "refs/heads/main"]);
    fs::create_dir_all(h.join("one")).unwrap();
    for repo in ["one/a", "one/b"] {
        run(&h, "jj", &["git", "clone", "source", repo]);
    }
    fs::write(src.join("file"), "new").unwrap();
    run(&src, "jj", &["commit", "-m", "new"]);
    run(&src, "jj", &["bookmark", "set", "main", "-r", "@-"]);
    (h.clone(), h.join("one/a"), h.join("one/b"))
}

fn operation(repo: &Path) -> String {
    run(
        repo,
        "jj",
        &[
            "--ignore-working-copy",
            "op",
            "log",
            "--no-graph",
            "-n1",
            "-T",
            "id",
        ],
    )
}

#[test]
fn refresh_from_task_advances_only_default_and_dry_run_is_read_only() {
    let (h, a, b) = fixture("refresh-task");
    let task = h.join("one/ws/a/task");
    fs::create_dir_all(task.parent().unwrap()).unwrap();
    run(
        &a,
        "jj",
        &["workspace", "add", task.to_str().unwrap(), "-r", "@-"],
    );
    let before = operation(&a);
    assert!(bay(&h)
        .current_dir(&task)
        .args(["refresh", "--dry-run"])
        .status()
        .unwrap()
        .success());
    assert_eq!(before, operation(&a));
    assert!(bay(&h)
        .current_dir(&task)
        .arg("refresh")
        .status()
        .unwrap()
        .success());
    assert_eq!(fs::read_to_string(a.join("file")).unwrap(), "new");
    // A selected integration branch may not have a cached bookmark yet.
    run(
        &b,
        "jj",
        &[
            "config",
            "set",
            "--repo",
            "revset-aliases.\"trunk()\"",
            "develop@origin",
        ],
    );
    let dry = bay(&h)
        .args(["refresh", "--dry-run", "b"])
        .output()
        .unwrap();
    assert!(dry.status.success());
    assert!(String::from_utf8_lossy(&dry.stdout).contains("skipped"));
    for other in [task, b] {
        assert_eq!(fs::read_to_string(other.join("file")).unwrap(), "old");
    }
}

#[test]
fn refresh_preserves_attached_branch_and_unsnapshotted_changes() {
    let (h, a, b) = fixture("refresh-dirty");
    run(&a, "git", &["switch", "-c", "feature"]);
    fs::write(b.join("untracked"), "mine").unwrap();
    let before = [operation(&a), operation(&b)];
    assert!(bay(&h)
        .args(["refresh", "--all"])
        .status()
        .unwrap()
        .success());
    assert_eq!(before, [operation(&a), operation(&b)]);
    assert_eq!(
        run(&a, "git", &["symbolic-ref", "HEAD"]).trim(),
        "refs/heads/feature"
    );
    assert_eq!(fs::read_to_string(b.join("untracked")).unwrap(), "mine");
    fs::remove_file(b.join("untracked")).unwrap();
    fs::write(b.join("file"), "mine").unwrap();
    assert!(bay(&h).args(["refresh", "b"]).status().unwrap().success());
    assert_eq!(before[1], operation(&b));
}

#[test]
fn refresh_preserves_bookmarked_and_unpublished_work() {
    let (h, a, b) = fixture("refresh-local");
    run(&a, "jj", &["bookmark", "create", "topic", "-r", "@"]);
    fs::write(b.join("file"), "local").unwrap();
    run(&b, "jj", &["commit", "-m", "unpublished"]);
    let head = |repo: &Path| {
        run(
            repo,
            "jj",
            &["log", "-r", "@", "--no-graph", "-T", "commit_id"],
        )
    };
    let before = [head(&a), head(&b)];
    assert!(bay(&h)
        .args(["refresh", "a", "b"])
        .status()
        .unwrap()
        .success());
    assert_eq!(before, [head(&a), head(&b)]);
}

#[test]
fn failed_fetch_does_not_apply_a_cached_advance_or_stop_the_batch() {
    let (h, a, b) = fixture("refresh-offline");
    run(&a, "jj", &["git", "fetch", "--remote", "origin"]);
    run(
        &a,
        "jj",
        &["git", "remote", "set-url", "origin", "../missing"],
    );
    let out = bay(&h).args(["refresh", "a", "b"]).output().unwrap();
    assert!(!out.status.success());
    assert_eq!(fs::read_to_string(a.join("file")).unwrap(), "old");
    assert_eq!(fs::read_to_string(b.join("file")).unwrap(), "new");
}

#[test]
fn refresh_skips_busy_store_and_uses_origin_head_for_builtin_trunk() {
    let (h, a, b) = fixture("refresh-busy");
    let lock = fs::File::open(a.join(".jj/repo")).unwrap();
    lock.try_lock().unwrap();
    run(
        &b,
        "jj",
        &["config", "unset", "--repo", "revset-aliases.\"trunk()\""],
    );
    run(
        &b,
        "git",
        &[
            "symbolic-ref",
            "refs/remotes/origin/HEAD",
            "refs/remotes/origin/main",
        ],
    );
    let out = bay(&h).args(["refresh", "--all"]).output().unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert!(String::from_utf8_lossy(&out.stdout).contains("busy"));
    assert_eq!(fs::read_to_string(a.join("file")).unwrap(), "old");
    assert_eq!(fs::read_to_string(b.join("file")).unwrap(), "new");
}

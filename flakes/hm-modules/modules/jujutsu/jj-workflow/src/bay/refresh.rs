//! Advance only an idle, colocated default workspace. Never rebase a task stack.
use super::{discover, discover_selected, err, select_repo, Record};
use anyhow::{bail, Context, Result};
use clap::Parser;
use std::collections::BTreeSet;
use std::ffi::OsString;
use std::fs::{self, File, TryLockError};
use std::path::Path;
use std::process::Command;

#[derive(Parser)]
#[command(name = "bay refresh", no_binary_name = true)]
struct Args {
    /// Refresh every configured repository instead of selecting repositories.
    #[arg(long, conflicts_with = "repos")]
    all: bool,
    /// Check against cached remote bookmarks without fetching or snapshotting.
    #[arg(long)]
    dry_run: bool,
    /// Repository names or paths. Defaults to the current repository.
    #[arg(value_name = "REPO")]
    repos: Vec<String>,
}

pub(super) fn run(args: Vec<OsString>) -> super::Result<()> {
    let mut args = Args::parse_from(args);
    let mut roots = BTreeSet::new();
    let mut failed = 0;
    // A separate clone under group/ws must not compete with the group's
    // direct child, even when that clone calls its workspace `default`.
    let canonical = |r: &Record| {
        r.main
            .as_ref()
            .is_some_and(|p| p.parent() == r.group.as_deref())
    };
    if args.all {
        for record in discover()?.into_iter().filter(canonical) {
            roots.extend(record.main);
        }
    } else {
        if args.repos.is_empty() {
            args.repos.push(".".into());
        }
        for repo in args.repos {
            let selected = discover_selected(&repo).and_then(|mut all| {
                all.retain(|r| r.main.is_none() || canonical(r));
                select_repo(&repo, &all)
            });
            match selected {
                Ok(record) => match record.main {
                    Some(root) => {
                        roots.insert(root);
                    }
                    None => println!("{repo}: skipped (default workspace path unavailable)"),
                },
                Err(error) => {
                    failed += 1;
                    eprintln!("{repo}: {}", error.message);
                }
            }
        }
    }
    for root in roots {
        if !root.join(".git").is_dir() {
            println!("{}: skipped (not a colocated group root)", root.display());
            continue;
        }
        match refresh(&root, args.dry_run) {
            Ok(status) => println!("{}: {status}", root.display()),
            Err(error) => {
                failed += 1;
                eprintln!("{}: {error:#}", root.display());
            }
        }
    }
    if failed > 0 {
        return Err(err(
            1,
            "refresh_failed",
            format!("{failed} refresh(es) failed"),
        ));
    }
    Ok(())
}

fn output(root: &Path, program: &str, args: &[&str]) -> Result<String> {
    let out = Command::new(program)
        .current_dir(root)
        .env("GIT_TERMINAL_PROMPT", "0")
        .env("SSH_ASKPASS_REQUIRE", "never")
        .args(args)
        .output()?;
    if !out.status.success() {
        bail!(
            "{program} failed: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        );
    }
    Ok(String::from_utf8(out.stdout)?.trim().to_owned())
}

fn integration(root: &Path) -> Result<Option<String>> {
    let alias = output(
        root,
        "jj",
        &[
            "--ignore-working-copy",
            "config",
            "list",
            "--include-defaults",
            "-T",
            r#"if(source == "default", "builtin", value.as_string())"#,
            r#"revset-aliases."trunk()""#,
        ],
    )?;
    // jj's built-in latest(...) can pick another remote or a different branch.
    let branch = if alias == "builtin" {
        let head =
            fs::read_to_string(root.join(".git/refs/remotes/origin/HEAD")).unwrap_or_default();
        head.trim()
            .strip_prefix("ref: refs/remotes/origin/")
            .map(str::to_owned)
    } else {
        alias.strip_suffix("@origin").map(str::to_owned)
    };
    Ok(branch.filter(|b| matches!(b.as_str(), "main" | "master" | "develop" | "dev" | "trunk")))
}

// jj can detach an attached Git branch even when @ is unchanged and empty.
fn idle(root: &Path, parent: &str) -> Result<bool> {
    Ok(fs::read_to_string(root.join(".git/HEAD"))?.trim() == parent
        && output(
            root,
            "git",
            &[
                "--no-optional-locks",
                "status",
                "--porcelain",
                "--untracked-files=normal",
            ],
        )?
        .is_empty())
}

fn refresh(root: &Path, dry_run: bool) -> Result<&'static str> {
    let store = File::open(root.join(".jj/repo"))?;
    match store.try_lock() {
        Ok(()) => (),
        Err(TryLockError::WouldBlock) => return Ok("skipped (busy)"),
        Err(TryLockError::Error(e)) => return Err(e.into()),
    }
    let log = |rev: &str, template: &str| {
        output(
            root,
            "jj",
            &[
                "--ignore-working-copy",
                "log",
                "--no-graph",
                "--color=never",
                "-r",
                rev,
                "-T",
                template,
            ],
        )
    };
    let eligible = r#"@ & default@ & visible_heads() & mutable() & empty() & description(exact:"") & ~merges() & ~bookmarks() & ~remote_bookmarks() & ~tags() & ~conflicts()"#;
    let state = log(
        eligible,
        r#"if(working_copies.len() <= 1, commit_id ++ " " ++ parents.map(|p| p.commit_id()).join(" "))"#,
    )?;
    let Some((id, parent)) = state.split_once(' ') else {
        return Ok("skipped (not an idle default)");
    };
    if !idle(root, parent)? {
        return Ok("skipped (attached, dirty or stale)");
    }
    let Some(branch) = integration(root)? else {
        return Ok("skipped (unknown integration branch)");
    };
    if !dry_run {
        output(
            root,
            "jj",
            &[
                "--ignore-working-copy",
                "--config",
                "git.abandon-unreachable-commits=false",
                "git",
                "fetch",
                "--remote",
                "origin",
                "--branch",
                &branch,
            ],
        )
        .context("fetch")?;
    }
    let remote = format!(r#"remote_bookmarks(exact:"{branch}", exact:"origin")"#);
    let tip = log(&remote, r#"if(conflict, "conflict", commit_id) ++ "\n""#)?;
    if tip.lines().count() != 1 || tip == "conflict" {
        return Ok("skipped (missing or conflicted integration tip)");
    }
    if !dry_run && !idle(root, parent)? {
        return Ok("fetched; skipped (checkout changed during fetch)");
    }
    if tip == parent {
        return Ok(if dry_run {
            "current (cached)"
        } else {
            "current"
        });
    }
    if log(&format!("{parent} & ::{tip}"), "commit_id")?.is_empty() {
        return Ok(if dry_run {
            "skipped (divergent, cached)"
        } else {
            "fetched; skipped (divergent)"
        });
    }
    if dry_run {
        return Ok("would advance (cached)");
    }
    // Snapshot from the default itself. Pin both ends and re-evaluate the
    // entire predicate inside the mutation, not just before the network call.
    let source = format!("exactly({id} & {eligible} & children(::{tip}), 1)");
    let dest = format!("exactly({tip} & exactly({remote}, 1), 1)");
    output(root, "jj", &["rebase", "-r", &source, "-d", &dest]).context("advance")?;
    Ok("advanced")
}

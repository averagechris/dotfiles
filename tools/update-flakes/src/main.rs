use chrono::{DateTime, Utc};
use serde::Deserialize;
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::env;
use std::ffi::{OsStr, OsString};
use std::fs;
use std::io::{ErrorKind, Write};
use std::os::unix::ffi::OsStrExt;
use std::path::{Component, Path, PathBuf};
use std::process::{Command, Stdio};

const DEFAULT_COOLDOWN_DAYS: i64 = 7;
const DEFAULT_COOLDOWN_INPUTS: &str = "";

#[derive(Debug)]
struct Config {
    check_only: bool,
    ignore_cooldown: bool,
    cooldown_days: i64,
    cooldown_inputs: HashSet<String>,
    update_flakes: bool,
    update_manual_packages: bool,
    selected_manual_packages: HashSet<String>,
    skipped_manual_packages: HashSet<String>,
    manual_versions: HashMap<String, String>,
    manifest_path: PathBuf,
    show_output: bool,
}

#[derive(Debug, Deserialize)]
struct Manifest {
    packages: Vec<ManualPackage>,
}

#[derive(Deserialize)]
struct LockPolicy {
    canonical_locks: Vec<PathBuf>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct ManualPackage {
    name: String,
    enabled: bool,
    kind: String,
    file: PathBuf,
    #[serde(default)]
    cooldown: bool,
    #[serde(default)]
    cooldown_days: Option<i64>,
    latest: LatestSource,
    #[serde(default)]
    assets: Vec<ArchiveAsset>,
    version_catalog: Option<String>,
    #[serde(default)]
    note: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(tag = "kind", rename_all = "kebab-case")]
enum LatestSource {
    Manual,
    GithubRelease {
        owner: String,
        repo: String,
        #[serde(default, rename = "stripPrefix")]
        strip_prefix: Option<String>,
    },
}

#[derive(Debug, Deserialize)]
struct ArchiveAsset {
    #[serde(default)]
    system: Option<String>,
    url: String,
    #[serde(default)]
    unpack: bool,
}

#[derive(Clone, Debug)]
struct GithubRelease {
    version: String,
    published_at: Option<DateTime<Utc>>,
}

#[derive(Debug)]
struct CommandOutput {
    stdout: String,
}

fn main() {
    if let Err(err) = run() {
        log_error(&err.to_string());
        std::process::exit(1);
    }
}

fn run() -> Result<(), Box<dyn std::error::Error>> {
    let repo_root = find_repo_root()?.canonicalize()?;
    let config = parse_args(&repo_root)?;

    env::set_current_dir(&repo_root)?;

    log_info("Starting updates...");
    if config.ignore_cooldown {
        log_warn("Cooldown checks are disabled for this run");
    } else {
        let mut inputs = config.cooldown_inputs.iter().cloned().collect::<Vec<_>>();
        inputs.sort();
        let inputs = inputs.join(",");
        log_info(&format!(
            "Cooldown: {}d for gated inputs/manual packages: {}",
            config.cooldown_days, inputs
        ));
    }
    println!();

    let candidate = config
        .update_flakes
        .then(|| update_all_flakes(&repo_root, &config))
        .transpose()?;

    if config.update_manual_packages {
        let catalog_root = candidate
            .as_ref()
            .map_or(repo_root.as_path(), |dir| dir.path());
        update_manual_packages(&repo_root, catalog_root, &config)?;
    }

    if config.check_only {
        log_info("Check complete. Run without --check to apply updates.");
    } else {
        log_info("Updates completed successfully!");
        log_info("");
        log_info("Next steps:");
        log_info("  1. Review changes: jj diff");
        log_info("  2. Test builds: nix flake check");
        log_info("  3. Describe: jj describe -m 'chore: update flake inputs and manual packages'");
        log_info("");
        log_info("Use --ignore-cooldown only after manually reviewing fresh upstream releases.");
    }

    Ok(())
}

fn parse_args(repo_root: &Path) -> Result<Config, Box<dyn std::error::Error>> {
    let cooldown_days = env::var("FLAKE_UPDATE_COOLDOWN_DAYS")
        .ok()
        .and_then(|value| value.parse::<i64>().ok())
        .unwrap_or(DEFAULT_COOLDOWN_DAYS);
    let cooldown_inputs_raw = env::var("FLAKE_UPDATE_COOLDOWN_INPUTS")
        .unwrap_or_else(|_| DEFAULT_COOLDOWN_INPUTS.to_string());

    let mut config = Config {
        check_only: false,
        ignore_cooldown: false,
        cooldown_days,
        cooldown_inputs: split_csv(&cooldown_inputs_raw),
        update_flakes: true,
        update_manual_packages: true,
        selected_manual_packages: HashSet::new(),
        skipped_manual_packages: env::var("MANUAL_PACKAGE_UPDATE_SKIP")
            .map(|value| split_csv(&value))
            .unwrap_or_default(),
        manual_versions: HashMap::new(),
        manifest_path: repo_root.join("manual-package-updates.json"),
        show_output: env::var("UPDATE_FLAKES_SHOW_OUTPUT")
            .map(|value| matches!(value.as_str(), "1" | "true" | "yes"))
            .unwrap_or(false),
    };

    let args = env::args().skip(1).collect::<Vec<_>>();
    let mut index = 0;
    while index < args.len() {
        match args[index].as_str() {
            "--check" => config.check_only = true,
            "--ignore-cooldown" => config.ignore_cooldown = true,
            "--cooldown-days" => {
                index += 1;
                config.cooldown_days = args
                    .get(index)
                    .ok_or("--cooldown-days requires a day count")?
                    .parse()?;
            }
            "--cooldown-inputs" => {
                index += 1;
                config.cooldown_inputs = split_csv(
                    args.get(index)
                        .ok_or("--cooldown-inputs requires a comma-separated input list")?,
                );
            }
            "--no-manual-packages" => config.update_manual_packages = false,
            "--manual-packages-only" => config.update_flakes = false,
            "--manual-package" | "--package" => {
                index += 1;
                config.selected_manual_packages.insert(
                    args.get(index)
                        .ok_or("--manual-package requires a package name")?
                        .to_string(),
                );
            }
            "--skip-manual-package" | "--skip-package" => {
                index += 1;
                config.skipped_manual_packages.insert(
                    args.get(index)
                        .ok_or("--skip-manual-package requires a package name")?
                        .to_string(),
                );
            }
            "--manual-version" | "--version" => {
                index += 1;
                let value = args
                    .get(index)
                    .ok_or("--manual-version requires name=version")?;
                let (name, version) = value
                    .split_once('=')
                    .ok_or("--manual-version requires name=version")?;
                config
                    .manual_versions
                    .insert(name.to_string(), version.to_string());
            }
            "--manifest" => {
                index += 1;
                config.manifest_path = PathBuf::from(
                    args.get(index)
                        .ok_or("--manifest requires a manifest path")?,
                );
            }
            "--show-output" => config.show_output = true,
            "--help" | "-h" => {
                print_help();
                std::process::exit(0);
            }
            other => return Err(format!("Unknown argument: {other}").into()),
        }
        index += 1;
    }

    Ok(config)
}

fn print_help() {
    println!(
        "Usage: update-flakes [OPTIONS]\n\n\
         Options:\n\
           --check                         Check for updates without applying\n\
           --ignore-cooldown               Disable flake/manual package cooldown checks\n\
           --cooldown-days DAYS            Cooldown window for gated inputs/packages\n\
           --cooldown-inputs CSV           Flake inputs gated by cooldown\n\
           --no-manual-packages            Only update flake inputs\n\
           --manual-packages-only          Only update manifest-enrolled manual packages\n\
           --manual-package NAME           Limit manual package updates to NAME\n\
           --skip-manual-package NAME      Skip a manifest-enrolled manual package\n\
           --manual-version NAME=VERSION   Provide an explicit version for a manual package\n\
           --manifest PATH                 Use an alternate manual package manifest\n\
           --show-output                   Stream full output from nix update commands\n"
    );
}

fn split_csv(value: &str) -> HashSet<String> {
    value
        .split(',')
        .map(str::trim)
        .filter(|item| !item.is_empty())
        .map(ToOwned::to_owned)
        .collect()
}

fn find_repo_root() -> Result<PathBuf, Box<dyn std::error::Error>> {
    if let Ok(root) = env::var("DOTFILES_REPO_ROOT") {
        return Ok(PathBuf::from(root));
    }

    let mut dir = env::current_dir()?;
    loop {
        if dir.join("flake.nix").exists() && dir.join("scripts").exists() {
            return Ok(dir);
        }
        if !dir.pop() {
            return Err("could not find dotfiles repository root".into());
        }
    }
}

fn update_all_flakes(
    repo_root: &Path,
    config: &Config,
) -> Result<tempfile::TempDir, Box<dyn std::error::Error>> {
    let policy_path = repo_root.join("maintenance/policy.json");
    let policy_file = fs::File::open(policy_path)?;
    if config.check_only {
        policy_file.lock_shared()?;
    } else {
        policy_file.lock()?;
    }
    let policy: LockPolicy = serde_json::from_reader(&policy_file)?;
    let locks = policy.canonical_locks;
    if locks.last().map(PathBuf::as_path) != Some(Path::new("flake.lock")) {
        return Err("canonical_locks must end with the root flake.lock".into());
    }
    let mut seen = HashSet::new();
    for lock in &locks {
        if lock.file_name() != Some(OsStr::new("flake.lock"))
            || !lock
                .components()
                .all(|part| matches!(part, Component::Normal(_)))
            || !seen.insert(lock)
        {
            return Err(format!("Invalid or duplicate canonical lock: {}", lock.display()).into());
        }
    }

    // In both modes, update a tracked copy in dependency order. Parents can
    // then read candidate child locks without changing the original checkout.
    let snapshot = tempfile::tempdir()?;
    snapshot_tracked_files(repo_root, snapshot.path())?;
    let original = locks
        .iter()
        .map(|lock| {
            let path = snapshot.path().join(lock);
            read_lock(&path).map_err(|err| format!("Cannot read {}: {err}", lock.display()))
        })
        .collect::<Result<Vec<_>, _>>()?;

    let nix_config = github_flake_config();
    for lock in &locks {
        let directory = lock.parent().expect("validated relative lockfile");
        update_flake(snapshot.path(), directory, config, nix_config.as_deref())?;
    }
    println!();

    if !config.check_only {
        let mut pending = Vec::new();
        for (lock, original) in locks.iter().zip(original) {
            let target = repo_root.join(lock);
            if read_lock(&target)? != original {
                return Err(format!("Lock changed during update: {}", lock.display()).into());
            }
            let updated_path = snapshot.path().join(lock);
            let updated = fs::read(&updated_path)?;
            if original.as_ref() != Some(&updated) {
                let mut staged = tempfile::NamedTempFile::new_in(target.parent().unwrap())?;
                let mode_source = if original.is_some() {
                    &target
                } else {
                    &updated_path
                };
                staged
                    .as_file()
                    .set_permissions(fs::metadata(mode_source)?.permissions())?;
                staged.write_all(&updated)?;
                pending.push((staged, target));
            }
        }
        for (staged, target) in pending {
            staged.persist(target)?;
        }
    }
    Ok(snapshot)
}

fn github_flake_config() -> Option<OsString> {
    let token = ["GH_TOKEN", "GITHUB_TOKEN"]
        .into_iter()
        .filter_map(|name| env::var(name).ok())
        .find_map(github_token)
        .or_else(|| {
            // Keep gh output private, including errors. A local gh login is optional.
            let output = Command::new("gh")
                .args(["auth", "token", "--hostname", "github.com"])
                .env_remove("GH_TOKEN")
                .env_remove("GITHUB_TOKEN")
                .output()
                .ok()?;
            if !output.status.success() {
                return None;
            }
            github_token(String::from_utf8(output.stdout).ok()?)
        })?;
    let mut config = env::var_os("NIX_CONFIG").unwrap_or_default();
    // Nix merges extra-access-tokens without replacing a configured token.
    config.push(format!("\nextra-access-tokens = github.com={token}\n"));
    Some(config)
}

fn github_token(token: String) -> Option<String> {
    let token = token.trim();
    if token.is_empty()
        || !token
            .bytes()
            .all(|byte| byte.is_ascii_graphic() && !matches!(byte, b'#' | b'\\'))
    {
        return None;
    }
    Some(token.to_owned())
}

fn flake_nix(nix_config: Option<&OsStr>) -> Command {
    let mut command = Command::new("nix");
    if let Some(nix_config) = nix_config {
        command.env("NIX_CONFIG", nix_config);
    }
    command
}

fn read_lock(path: &Path) -> std::io::Result<Option<Vec<u8>>> {
    match fs::read(path) {
        Ok(bytes) => Ok(Some(bytes)),
        Err(err) if err.kind() == ErrorKind::NotFound => Ok(None),
        Err(err) => Err(err),
    }
}

fn snapshot_tracked_files(
    repo_root: &Path,
    snapshot: &Path,
) -> Result<(), Box<dyn std::error::Error>> {
    let mut command = if repo_root.join(".jj").exists() && !repo_root.join(".git").exists() {
        let mut jj = Command::new("jj");
        jj.args([
            "--no-pager",
            "--ignore-working-copy",
            "file",
            "list",
            "--template",
            r#"path ++ "\0""#,
        ]);
        jj
    } else {
        let mut git = Command::new("git");
        git.args(["ls-files", "--deduplicate", "-z"]);
        git
    };
    let tracked = command.current_dir(repo_root).output()?;
    if !tracked.status.success() {
        return Err(format!(
            "Could not list tracked files with {}: {}",
            command.get_program().to_string_lossy(),
            String::from_utf8_lossy(&tracked.stderr)
        )
        .into());
    }
    for file in tracked
        .stdout
        .split(|byte| *byte == 0)
        .filter(|file| !file.is_empty())
    {
        let file = Path::new(OsStr::from_bytes(file));
        let source = repo_root.join(file);
        let target = snapshot.join(file);
        let metadata = match fs::symlink_metadata(&source) {
            Ok(metadata) => metadata,
            Err(err) if err.kind() == ErrorKind::NotFound => continue,
            Err(err) => return Err(err.into()),
        };
        fs::create_dir_all(target.parent().unwrap())?;
        if metadata.is_symlink() {
            std::os::unix::fs::symlink(fs::read_link(source)?, target)?;
        } else if metadata.is_file() {
            fs::copy(source, target)?;
        }
    }
    Ok(())
}

fn update_flake(
    snapshot: &Path,
    directory: &Path,
    config: &Config,
    nix_config: Option<&OsStr>,
) -> Result<(), Box<dyn std::error::Error>> {
    let flake_path = snapshot.join(directory);
    let flake_name = if directory.as_os_str().is_empty() {
        "top-level".into()
    } else {
        directory
            .strip_prefix("flakes")
            .unwrap_or(directory)
            .display()
            .to_string()
    };

    if config.check_only {
        log_info(&format!("Checking {flake_name}..."));
    } else {
        log_info(&format!("Updating {flake_name}..."));
    }

    let mut has_cooldown_input = false;
    let mut update_inputs = Vec::new();
    let lock_path = flake_path.join("flake.lock");

    if !config.ignore_cooldown && lock_path.exists() {
        for input in list_updateable_inputs(&lock_path)? {
            if config.cooldown_inputs.contains(&input) {
                has_cooldown_input = true;
                if input_passes_cooldown(&flake_name, &flake_path, &input, config, nix_config)? {
                    update_inputs.push(input);
                }
            } else {
                update_inputs.push(input);
            }
        }

        if !has_cooldown_input {
            update_inputs.clear();
        } else if update_inputs.is_empty() {
            log_info(&format!(
                "  No updateable inputs remain for {flake_name} after cooldown checks"
            ));
            return Ok(());
        }
    }

    let input_args = if config.ignore_cooldown || update_inputs.is_empty() {
        Vec::new()
    } else {
        update_inputs
    };

    let before = read_lock(&lock_path)?;
    let dir = if directory.as_os_str().is_empty() {
        Path::new(".")
    } else {
        directory
    };
    let mut args = vec!["flake".to_string(), "update".to_string()];
    args.extend(input_args);
    args.extend([
        "--flake".to_string(),
        format!("path:.?dir={}", dir.display()),
        "--output-lock-file".to_string(),
        lock_path.display().to_string(),
    ]);
    let mut command = flake_nix(nix_config);
    command.current_dir(snapshot).args(&args);
    if config.show_output {
        let status = command.status()?;
        if !status.success() {
            return Err(format!("nix flake update for {flake_name} failed with {status}").into());
        }
    } else {
        capture_command(&mut command)?;
    }

    if config.check_only {
        let after = fs::read(&lock_path)?;
        let changed = match before {
            Some(before) => changed_lock_nodes(&before, &after)?,
            None => vec!["<new lock file>".to_string()],
        };
        if changed.is_empty() {
            log_info(&format!("  {flake_name} is up to date"));
        } else {
            log_info(&format!(
                "  Updates available for {flake_name}: {}",
                changed.join(", ")
            ));
        }
    }

    Ok(())
}

fn list_updateable_inputs(lock_path: &Path) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let lock: Value = serde_json::from_str(&fs::read_to_string(lock_path)?)?;
    let nodes = lock
        .get("nodes")
        .and_then(Value::as_object)
        .ok_or("flake.lock is missing nodes")?;
    let root_inputs = nodes
        .get("root")
        .and_then(|root| root.get("inputs"))
        .and_then(Value::as_object)
        .ok_or("flake.lock is missing root inputs")?;

    let mut inputs = Vec::new();
    for (name, node_ref) in root_inputs {
        let Some(node_ref) = node_ref.as_str() else {
            continue;
        };
        if nodes.contains_key(node_ref) {
            inputs.push(name.clone());
        }
    }

    Ok(inputs)
}

/// Compare both complete lock graphs, including removed nodes and follows edges.
fn changed_lock_nodes(
    current_lock: &[u8],
    candidate_lock: &[u8],
) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let current: Value = serde_json::from_slice(current_lock)?;
    let candidate: Value = serde_json::from_slice(candidate_lock)?;
    let current_nodes = current["nodes"]
        .as_object()
        .ok_or("current lock has no nodes")?;
    let candidate_nodes = candidate["nodes"]
        .as_object()
        .ok_or("candidate lock has no nodes")?;

    let mut changed = Vec::new();
    for name in current_nodes.keys().chain(candidate_nodes.keys()) {
        if name == "root" {
            continue;
        }
        if current_nodes.get(name) != candidate_nodes.get(name) {
            // Nested duplicates are suffixed like `ctx_2`; report the base name.
            let base = name
                .rsplit_once('_')
                .filter(|(_, suffix)| suffix.chars().all(|c| c.is_ascii_digit()))
                .map_or(name.as_str(), |(base, _)| base);
            let base = base.to_string();
            changed.push(base);
        }
    }
    if changed.is_empty() && current != candidate {
        changed.push("<input graph>".to_string());
    }
    changed.sort();
    changed.dedup();
    Ok(changed)
}

fn input_passes_cooldown(
    flake_name: &str,
    flake_path: &Path,
    input_name: &str,
    config: &Config,
    nix_config: Option<&OsStr>,
) -> Result<bool, Box<dyn std::error::Error>> {
    let Some(input_ref) = input_ref_from_lock(&flake_path.join("flake.lock"), input_name)? else {
        log_warn(&format!(
            "  Skipping {flake_name} input '{input_name}': cannot determine candidate ref for cooldown check"
        ));
        return Ok(false);
    };

    let args = vec!["flake", "metadata", "--json", &input_ref];
    let output = match capture_command(flake_nix(nix_config).args(&args)) {
        Ok(output) => output,
        Err(_) => {
            log_warn(&format!(
                "  Skipping {flake_name} input '{input_name}': cannot determine candidate age for {input_ref}"
            ));
            return Ok(false);
        }
    };
    let metadata: Value = serde_json::from_str(&output.stdout)?;
    let Some(last_modified) = metadata
        .get("locked")
        .and_then(|locked| locked.get("lastModified"))
        .and_then(Value::as_i64)
    else {
        log_warn(&format!(
            "  Skipping {flake_name} input '{input_name}': metadata for {input_ref} has no lastModified"
        ));
        return Ok(false);
    };

    let age_seconds = Utc::now().timestamp() - last_modified;
    let cooldown_seconds = config.cooldown_days * 24 * 60 * 60;
    let age_days = age_seconds / 86_400;
    if age_seconds < cooldown_seconds {
        log_warn(&format!(
            "  Skipping {flake_name} input '{input_name}': latest {input_ref} is {age_days}d old; cooldown is {}d",
            config.cooldown_days
        ));
        return Ok(false);
    }

    Ok(true)
}

fn input_ref_from_lock(
    lock_path: &Path,
    input_name: &str,
) -> Result<Option<String>, Box<dyn std::error::Error>> {
    let lock: Value = serde_json::from_str(&fs::read_to_string(lock_path)?)?;
    let nodes = lock
        .get("nodes")
        .and_then(Value::as_object)
        .ok_or("flake.lock is missing nodes")?;
    let Some(node_ref) = nodes
        .get("root")
        .and_then(|root| root.get("inputs"))
        .and_then(|inputs| inputs.get(input_name))
        .and_then(Value::as_str)
    else {
        return Ok(None);
    };
    let Some(node) = nodes.get(node_ref).and_then(Value::as_object) else {
        return Ok(None);
    };
    let source = node
        .get("original")
        .or_else(|| node.get("locked"))
        .and_then(Value::as_object);
    let Some(source) = source else {
        return Ok(None);
    };
    let Some(input_type) = source.get("type").and_then(Value::as_str) else {
        return Ok(None);
    };

    let ref_string = match input_type {
        "github" => {
            let mut reference = format!(
                "github:{}/{}",
                source
                    .get("owner")
                    .and_then(Value::as_str)
                    .ok_or("github input missing owner")?,
                source
                    .get("repo")
                    .and_then(Value::as_str)
                    .ok_or("github input missing repo")?
            );
            if let Some(branch) = source.get("ref").and_then(Value::as_str) {
                reference.push('/');
                reference.push_str(branch);
            }
            reference
        }
        "sourcehut" => {
            let mut reference = format!(
                "sourcehut:{}/{}",
                source
                    .get("owner")
                    .and_then(Value::as_str)
                    .ok_or("sourcehut input missing owner")?,
                source
                    .get("repo")
                    .and_then(Value::as_str)
                    .ok_or("sourcehut input missing repo")?
            );
            if let Some(branch) = source.get("ref").and_then(Value::as_str) {
                reference.push('/');
                reference.push_str(branch);
            }
            reference
        }
        "git" => {
            let mut reference = format!(
                "git+{}",
                source
                    .get("url")
                    .and_then(Value::as_str)
                    .ok_or("git input missing url")?
            );
            if let Some(branch) = source.get("ref").and_then(Value::as_str) {
                reference.push_str("?ref=");
                reference.push_str(branch);
            }
            reference
        }
        _ => return Ok(None),
    };

    Ok(Some(ref_string))
}

fn update_manual_packages(
    repo_root: &Path,
    catalog_root: &Path,
    config: &Config,
) -> Result<(), Box<dyn std::error::Error>> {
    log_info("=== Updating manifest-enrolled manual packages ===");
    let manifest_path = absolutize(repo_root, &config.manifest_path);
    let manifest: Manifest = serde_json::from_str(&fs::read_to_string(&manifest_path)?)?;

    for package in manifest.packages {
        let package_selected = config.selected_manual_packages.contains(&package.name);
        if !config.selected_manual_packages.is_empty() && !package_selected {
            continue;
        }
        if config.skipped_manual_packages.contains(&package.name) {
            log_info(&format!("Skipping {}: skipped by CLI/env", package.name));
            continue;
        }
        if !package.enabled {
            if package_selected {
                let note = package.note.as_deref().unwrap_or("disabled in manifest");
                log_info(&format!("Skipping {}: {note}", package.name));
            }
            continue;
        }
        if package.kind != "archive" {
            if package_selected {
                log_warn(&format!(
                    "Skipping {}: updater kind '{}' is not implemented yet",
                    package.name, package.kind
                ));
            }
            continue;
        }
        update_archive_package(repo_root, catalog_root, config, &package, package_selected)?;
    }
    println!();
    Ok(())
}

fn update_archive_package(
    repo_root: &Path,
    catalog_root: &Path,
    config: &Config,
    package: &ManualPackage,
    package_selected: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    let package_file = repo_root.join(&package.file);
    let current_text = fs::read_to_string(&package_file)?;
    let current_version = extract_nix_string_attr(&current_text, "version")
        .ok_or_else(|| format!("{} has no version attribute", package.file.display()))?;

    let versions: Option<HashSet<String>> = if let Some(catalog) = &package.version_catalog {
        let output = capture_command(Command::new("nix").current_dir(catalog_root).args([
            "eval",
            "--json",
            "--no-update-lock-file",
            catalog,
        ]))?;
        Some(serde_json::from_str(&output.stdout)?)
    } else {
        None
    };
    let release = resolve_target_version(
        config,
        package,
        package_selected,
        &current_version,
        versions.as_ref(),
    )?;
    let target = release.as_ref().map_or(&current_version, |r| &r.version);
    if versions
        .as_ref()
        .is_some_and(|available| !available.contains(target))
    {
        return Err(format!(
            "{} {target} is unavailable in the locked catalog. Review the supported releases before selecting a replacement.",
            package.name
        ).into());
    }
    let Some(release) = release else {
        return Ok(());
    };

    if release.version == current_version {
        if package_selected || config.check_only {
            log_info(&format!(
                "{} is up to date ({current_version})",
                package.name
            ));
        }
        return Ok(());
    }

    if !config.ignore_cooldown && package.cooldown {
        let cooldown_days = package.cooldown_days.unwrap_or(config.cooldown_days);
        if let Some(published_at) = release.published_at {
            let age = Utc::now() - published_at;
            if age.num_days() < cooldown_days {
                log_warn(&format!(
                    "Skipping {}: latest {} is {}d old; cooldown is {}d",
                    package.name,
                    release.version,
                    age.num_days(),
                    cooldown_days
                ));
                return Ok(());
            }
        } else {
            log_warn(&format!(
                "{}: cannot determine release age for cooldown; continuing because the target version was provided explicitly",
                package.name
            ));
        }
    }

    log_info(&format!(
        "{}: {current_version} -> {}",
        package.name, release.version
    ));

    let mut hashes = Vec::new();
    for asset in &package.assets {
        let url = asset.url.replace("{version}", &release.version);
        if config.check_only {
            if config.show_output {
                let label = asset.system.as_deref().unwrap_or("source");
                log_info(&format!("  would prefetch {label}: {url}"));
            }
            continue;
        }
        if config.show_output {
            let label = asset.system.as_deref().unwrap_or("source");
            log_info(&format!("  prefetching {label}: {url}"));
        }
        let hash = prefetch_url(&url, asset.unpack)?;
        if config.show_output {
            let label = asset.system.as_deref().unwrap_or("source");
            log_info(&format!("  {label}: {hash}"));
        }
        hashes.push((asset.system.clone(), hash));
    }

    if config.check_only {
        log_info(&format!(
            "  Updates available for {}; would refresh {} asset hash(es)",
            package.name,
            package.assets.len()
        ));
        return Ok(());
    }

    let mut new_text = replace_nix_string_attr_once(&current_text, "version", &release.version)?;
    for (system, hash) in hashes {
        new_text = replace_hash(&new_text, system.as_deref(), &hash)?;
    }
    fs::write(package_file, new_text)?;
    log_info(&format!(
        "  Updated {}; refreshed {} asset hash(es)",
        package.file.display(),
        package.assets.len()
    ));

    Ok(())
}

fn resolve_target_version(
    config: &Config,
    package: &ManualPackage,
    package_selected: bool,
    current_version: &str,
    versions: Option<&HashSet<String>>,
) -> Result<Option<GithubRelease>, Box<dyn std::error::Error>> {
    if let Some(version) = config.manual_versions.get(&package.name) {
        return Ok(Some(GithubRelease {
            version: version.clone(),
            published_at: None,
        }));
    }

    match &package.latest {
        LatestSource::Manual => {
            if package_selected {
                log_info(&format!(
                    "Skipping {}: manifest requires --manual-version {}=<version>",
                    package.name, package.name
                ));
            }
            Ok(None)
        }
        LatestSource::GithubRelease {
            owner,
            repo,
            strip_prefix,
        } => {
            let min_age_days = (!config.ignore_cooldown && package.cooldown)
                .then(|| package.cooldown_days.unwrap_or(config.cooldown_days));
            match github_releases(owner, repo) {
                Ok(releases) => select_github_release(
                    &package.name,
                    &releases,
                    strip_prefix.as_deref(),
                    min_age_days,
                    current_version,
                    versions,
                ),
                Err(err) => {
                    log_warn(&format!(
                        "Skipping {}: cannot query GitHub releases for {owner}/{repo}: {err}",
                        package.name
                    ));
                    Ok(None)
                }
            }
        }
    }
}

fn github_releases(owner: &str, repo: &str) -> Result<Vec<Value>, Box<dyn std::error::Error>> {
    let output = github_api_get(&format!("repos/{owner}/{repo}/releases?per_page=50"))?;
    Ok(serde_json::from_str(&output.stdout)?)
}

fn select_github_release(
    package_name: &str,
    releases: &[Value],
    strip_prefix: Option<&str>,
    min_age_days: Option<i64>,
    current_version: &str,
    versions: Option<&HashSet<String>>,
) -> Result<Option<GithubRelease>, Box<dyn std::error::Error>> {
    let mut newest_non_prerelease: Option<GithubRelease> = None;
    for release in releases {
        if release
            .get("prerelease")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            continue;
        }

        let Some(candidate) = parse_github_release(release, strip_prefix)? else {
            continue;
        };

        // Stop at the current pin, even if it is still inside the cooldown.
        if candidate.version == current_version {
            return Ok(Some(candidate));
        }
        if versions.is_some_and(|available| !available.contains(&candidate.version)) {
            continue;
        }
        if newest_non_prerelease.is_none() {
            newest_non_prerelease = Some(candidate.clone());
        }

        let Some(min_age_days) = min_age_days else {
            return Ok(Some(candidate));
        };

        let Some(published_at) = candidate.published_at else {
            continue;
        };
        let age_days = (Utc::now() - published_at).num_days();
        if age_days >= min_age_days {
            if let Some(latest) = &newest_non_prerelease {
                if latest.version != candidate.version {
                    let latest_age = latest
                        .published_at
                        .map(|date| (Utc::now() - date).num_days())
                        .map(|age| format!("{age}d old"))
                        .unwrap_or_else(|| "unknown age".to_string());
                    log_info(&format!(
                        "{package_name}: latest {} is {latest_age}; selecting cooldown-safe {} ({age_days}d old)",
                        latest.version, candidate.version
                    ));
                }
            }
            return Ok(Some(candidate));
        }
    }

    if let (Some(latest), Some(min_age_days)) = (newest_non_prerelease, min_age_days) {
        let latest_age = latest
            .published_at
            .map(|date| (Utc::now() - date).num_days())
            .map(|age| format!("{age}d old"))
            .unwrap_or_else(|| "unknown age".to_string());
        log_warn(&format!(
            "Skipping {package_name}: no release in the first 50 GitHub releases is at least {min_age_days}d old; latest {} is {latest_age}",
            latest.version
        ));
    } else {
        log_warn(&format!(
            "Skipping {package_name}: no non-prerelease GitHub releases found"
        ));
    }

    Ok(None)
}

#[test]
fn cooldown_never_searches_past_the_current_pin() {
    let releases = [
        serde_json::json!({"tag_name": "v3", "published_at": Utc::now().to_rfc3339()}),
        serde_json::json!({"tag_name": "v2", "published_at": "2020-01-01T00:00:00Z"}),
    ];
    for (current, expected) in [("3", "3"), ("2", "2"), ("1", "2")] {
        let chosen = select_github_release("example", &releases, Some("v"), Some(7), current, None)
            .unwrap()
            .unwrap();
        assert_eq!(chosen.version, expected);
    }
}

#[test]
fn catalog_limits_upgrades_and_search_stops_at_the_current_pin() {
    let releases = ["v4", "v3", "v2", "v1"]
        .map(|tag| serde_json::json!({"tag_name": tag, "published_at": "2020-01-01T00:00:00Z"}));
    for days in [Some(7), None] {
        let select = |available: &[&str]| {
            let versions = available.iter().map(|s| s.to_string()).collect();
            select_github_release("example", &releases, Some("v"), days, "2", Some(&versions))
        };
        assert_eq!(select(&["2", "3"]).unwrap().unwrap().version, "3");
        assert_eq!(select(&["1", "2"]).unwrap().unwrap().version, "2");
        assert_eq!(select(&["1"]).unwrap().unwrap().version, "2");
    }
}

fn github_api_get(endpoint: &str) -> Result<CommandOutput, Box<dyn std::error::Error>> {
    if let Ok(output) = run_capture("gh", ["api", endpoint]) {
        return Ok(output);
    }

    let url = format!("https://api.github.com/{endpoint}");
    let mut command = Command::new("curl");
    command.args(["-fsSL", "-H", "User-Agent: dotfiles-update-flakes"]);
    if let Ok(token) = env::var("GITHUB_TOKEN").or_else(|_| env::var("GH_TOKEN")) {
        command.args(["-H", &format!("Authorization: Bearer {token}")]);
    }
    command.arg(url);

    let output = command
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .output()?;
    let stdout = String::from_utf8_lossy(&output.stdout).to_string();
    let stderr = String::from_utf8_lossy(&output.stderr).to_string();
    if !output.status.success() {
        return Err(format!("curl failed with status {}\n{stderr}", output.status).into());
    }
    Ok(CommandOutput { stdout })
}

fn parse_github_release(
    release: &Value,
    strip_prefix: Option<&str>,
) -> Result<Option<GithubRelease>, Box<dyn std::error::Error>> {
    let Some(tag) = release.get("tag_name").and_then(Value::as_str) else {
        return Ok(None);
    };
    let version = strip_prefix
        .and_then(|prefix| tag.strip_prefix(prefix))
        .unwrap_or(tag)
        .to_string();
    let published_at = release
        .get("published_at")
        .and_then(Value::as_str)
        .and_then(|date| DateTime::parse_from_rfc3339(date).ok())
        .map(|date| date.with_timezone(&Utc));

    Ok(Some(GithubRelease {
        version,
        published_at,
    }))
}

fn prefetch_url(url: &str, unpack: bool) -> Result<String, Box<dyn std::error::Error>> {
    let mut args = vec!["store", "prefetch-file", "--json"];
    if unpack {
        args.push("--unpack");
    }
    args.push(url);
    let output = run_capture("nix", &args)?;
    let json: Value = serde_json::from_str(&output.stdout)?;
    let hash = json
        .get("hash")
        .and_then(Value::as_str)
        .ok_or("nix store prefetch-file output has no hash")?;
    Ok(hash.to_string())
}

fn extract_nix_string_attr(text: &str, attr: &str) -> Option<String> {
    let needle = format!("{attr} = \"");
    let start = text.find(&needle)? + needle.len();
    let end = text[start..].find('"')? + start;
    Some(text[start..end].to_string())
}

fn replace_nix_string_attr_once(
    text: &str,
    attr: &str,
    value: &str,
) -> Result<String, Box<dyn std::error::Error>> {
    let needle = format!("{attr} = \"");
    let start = text
        .find(&needle)
        .ok_or_else(|| format!("could not find attr {attr}"))?
        + needle.len();
    let end = text[start..]
        .find('"')
        .ok_or_else(|| format!("could not find end quote for attr {attr}"))?
        + start;
    let mut out = String::with_capacity(text.len() + value.len());
    out.push_str(&text[..start]);
    out.push_str(value);
    out.push_str(&text[end..]);
    Ok(out)
}

fn replace_hash(
    text: &str,
    system: Option<&str>,
    hash: &str,
) -> Result<String, Box<dyn std::error::Error>> {
    if let Some(system) = system {
        let block_start_marker = format!("{system} = {{");
        let block_start = text
            .find(&block_start_marker)
            .ok_or_else(|| format!("could not find asset block for {system}"))?;
        let rest = &text[block_start..];
        let hash_offset = rest
            .find("hash = \"")
            .ok_or_else(|| format!("could not find hash in asset block for {system}"))?;
        replace_hash_at(text, block_start + hash_offset, hash)
    } else {
        let hash_offset = text.find("hash = \"").ok_or("could not find source hash")?;
        replace_hash_at(text, hash_offset, hash)
    }
}

fn replace_hash_at(
    text: &str,
    hash_attr_start: usize,
    hash: &str,
) -> Result<String, Box<dyn std::error::Error>> {
    let value_start = hash_attr_start + "hash = \"".len();
    let value_end = text[value_start..]
        .find('"')
        .ok_or("could not find end quote for hash")?
        + value_start;
    let mut out = String::with_capacity(text.len() + hash.len());
    out.push_str(&text[..value_start]);
    out.push_str(hash);
    out.push_str(&text[value_end..]);
    Ok(out)
}

fn absolutize(repo_root: &Path, path: &Path) -> PathBuf {
    if path.is_absolute() {
        path.to_path_buf()
    } else {
        repo_root.join(path)
    }
}

fn run_capture<I, S>(program: &str, args: I) -> Result<CommandOutput, Box<dyn std::error::Error>>
where
    I: IntoIterator<Item = S>,
    S: AsRef<OsStr>,
{
    capture_command(Command::new(program).args(args))
}

fn capture_command(command: &mut Command) -> Result<CommandOutput, Box<dyn std::error::Error>> {
    let output = command.output()?;
    let stdout = String::from_utf8_lossy(&output.stdout).to_string();
    let stderr = String::from_utf8_lossy(&output.stderr).to_string();
    if !output.status.success() {
        let program = command.get_program().to_string_lossy();
        return Err(format!("{program} failed with status {}\n{stderr}", output.status).into());
    }
    Ok(CommandOutput { stdout })
}

fn log_info(message: &str) {
    println!("\x1b[0;32m[INFO]\x1b[0m {message}");
}

fn log_warn(message: &str) {
    println!("\x1b[1;33m[WARN]\x1b[0m {message}");
}

fn log_error(message: &str) {
    eprintln!("\x1b[0;31m[ERROR]\x1b[0m {message}");
}

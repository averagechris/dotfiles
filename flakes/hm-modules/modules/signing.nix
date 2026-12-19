# SSH commit signing for git and jj.
#
# Each machine signs with its own RSA-4096 SSH key at ~/.ssh/commit_signing,
# created on first activation. The private key never leaves the machine and
# is not stored in this repository. Register the public key on GitHub as a
# signing key once per machine (see docs/ssh-signing.md).
#
# RSA-4096 hedges against the December 2026 concerns about 256-bit curves
# (Ed25519/P-256) until GitHub accepts post-quantum SSH signing keys.
#
# `dotfiles.signing.yubikey.enable` adds `yubikey-signing` (see
# docs/ssh-signing.md). Interactive commits sign with an inserted YubiKey's
# touch-only key; agents and unplugged sessions keep the software key above.
# jj then signs on push instead of on every rewrite, so a touch is only
# needed per pushed commit.
{
  config,
  lib,
  pkgs,
  dotfiles_lib,
  ...
}: let
  cfg = config.dotfiles.signing;
  home = config.home.homeDirectory;
  keyPath = "${home}/.ssh/commit_signing";
  allowedSigners = "${home}/.ssh/allowed_signers";
  sshKeygen = "${pkgs.openssh}/bin/ssh-keygen";

  yubikeySigning = pkgs.writeShellApplication {
    name = "yubikey-signing";
    runtimeInputs = [pkgs.yubikey-manager pkgs.pam_u2f];
    runtimeEnv.YUBIKEY_SIGNING_SSH_KEYGEN = sshKeygen;
    text = builtins.readFile ./yubikey-signing.sh;
  };

  # git and jj take a program path, not a command line.
  signingProgram =
    if cfg.yubikey.enable
    then "${pkgs.writeShellScript "ssh-keygen-yubikey" ''exec ${yubikeySigning}/bin/yubikey-signing keygen "$@"''}"
    else sshKeygen;
in {
  options.dotfiles.signing = with dotfiles_lib.options; {
    enable = mkDefaultEnabledOption "per-machine SSH commit signing for git and jj.";

    emails = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["chris@thesogu.com" "chris.cummings@sureapp.com"];
      description = "Committer emails trusted for this machine's key in allowed_signers.";
    };

    yubikey.enable = lib.mkEnableOption "YubiKey commit signing with the yubikey-signing helper";
  };

  config = lib.mkIf cfg.enable {
    home.packages = lib.optionals cfg.yubikey.enable [yubikeySigning pkgs.yubikey-manager];

    # Teaches agents to sign with the PIN key when asked; the user enters
    # the PIN in a private prompt and touches the key.
    dotfiles.agentSkills.yubikey-signing = lib.mkIf cfg.yubikey.enable {
      source = ./yubikey-signing-skill;
      targets = ["opencode" "codex" "claude-code"];
    };

    programs.git = {
      enable = true;
      signing = {
        signByDefault = true;
        format = "ssh";
        key = "${keyPath}.pub";
      };
      settings.gpg.ssh = {
        program = signingProgram;
        allowedSignersFile = allowedSigners;
      };
    };

    programs.jujutsu.settings = {
      signing = {
        # A YubiKey touch on every jj rewrite would be unusable, so sign
        # unsigned commits at push time instead.
        behavior =
          if cfg.yubikey.enable
          then "drop"
          else "own";
        backend = "ssh";
        key = "${keyPath}.pub";
        backends.ssh = {
          program = signingProgram;
          allowed-signers = allowedSigners;
        };
      };
      revsets = lib.mkIf cfg.yubikey.enable {
        git-sign-on-push = "~signed() & mine()";
      };
    };

    # Create the key once, then trust it locally so `git verify-tag`,
    # `git log --show-signature`, and jj signature display work.
    home.activation.commit-signing-key = lib.hm.dag.entryAfter ["writeBoundary"] ''
      host=$(${pkgs.coreutils}/bin/uname -n)
      host=''${host%%.*}
      if [[ ! -f ${keyPath} ]]; then
        run mkdir -p ${home}/.ssh
        run chmod 700 ${home}/.ssh
        run ${sshKeygen} -q -t rsa -b 4096 -N "" -C "commit-signing@$host" -f ${keyPath}
        echo "New commit signing key. Register it on GitHub:"
        echo "  gh ssh-key add ${keyPath}.pub --type signing --title \"$host commit signing\""
      fi
      if [[ -f ${keyPath} && ! -f ${keyPath}.pub ]]; then
        run sh -c '${sshKeygen} -y -f ${keyPath} > ${keyPath}.pub'
      fi
      # Trust this machine's key and any YubiKeys enrolled by yubikey-signing.
      signers=""
      for pub in ${keyPath}.pub ${home}/.ssh/id_ed25519_sk_yk*.pub; do
        if [[ -f $pub ]]; then
          signers+="${lib.concatStringsSep "," cfg.emails} $(cat "$pub")"$'\n'
        fi
      done
      if [[ -n $signers ]]; then
        run sh -c 'printf "%s" "$1" > "$2"' _ "$signers" ${allowedSigners}
      fi

      # The retired GPG module wrote its key ID to ~/.gitconfig, which git reads
      # after the Home Manager config and which would override this SSH key.
      if [[ -f ${home}/.gitconfig ]]; then
        run ${config.programs.git.package}/bin/git config --file ${home}/.gitconfig --unset-all user.signingkey || true
      fi
    '';
  };
}

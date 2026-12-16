# SSH commit signing for git and jj.
#
# Each machine signs with its own RSA-4096 SSH key at ~/.ssh/commit_signing,
# created on first activation. The private key never leaves the machine and
# is not stored in this repository. Register the public key on GitHub as a
# signing key once per machine (see docs/ssh-signing.md).
#
# RSA-4096 hedges against the December 2026 concerns about 256-bit curves
# (Ed25519/P-256) until GitHub accepts post-quantum SSH signing keys.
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
in {
  options.dotfiles.signing = with dotfiles_lib.options; {
    enable = mkDefaultEnabledOption "per-machine SSH commit signing for git and jj.";

    emails = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["chris@thesogu.com" "chris.cummings@sureapp.com"];
      description = "Committer emails trusted for this machine's key in allowed_signers.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.git = {
      enable = true;
      signing = {
        signByDefault = true;
        format = "ssh";
        key = "${keyPath}.pub";
      };
      settings.gpg.ssh = {
        program = sshKeygen;
        allowedSignersFile = allowedSigners;
      };
    };

    programs.jujutsu.settings.signing = {
      behavior = "own";
      backend = "ssh";
      key = "${keyPath}.pub";
      backends.ssh = {
        program = sshKeygen;
        allowed-signers = allowedSigners;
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
      if [[ -f ${keyPath}.pub ]]; then
        run sh -c 'echo "${lib.concatStringsSep "," cfg.emails} $(cat ${keyPath}.pub)" > ${allowedSigners}'
      fi

      # The retired GPG module wrote its key ID to ~/.gitconfig, which git reads
      # after the Home Manager config and which would override this SSH key.
      if [[ -f ${home}/.gitconfig ]]; then
        run ${config.programs.git.package}/bin/git config --file ${home}/.gitconfig --unset-all user.signingkey || true
      fi
    '';
  };
}

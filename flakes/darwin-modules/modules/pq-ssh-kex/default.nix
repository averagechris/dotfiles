{
  config,
  lib,
  ...
}: let
  cfg = config.dotfiles.pqSshKex;
in {
  options.dotfiles.pqSshKex = {
    enable = lib.mkEnableOption ''
      hybrid post-quantum key exchange first for every outbound ssh
      connection. Servers without it still connect on the next algorithm
    '';
  };

  config = lib.mkIf cfg.enable {
    # macOS ships 100-macos.conf, which includes /etc/ssh/crypto.conf and puts
    # classical ecdh-sha2-nistp256 first. ssh keeps the first value it reads
    # for each option, and ssh_config.d files load in name order, so this file
    # must sort before 100-macos.conf. programs.ssh.extraConfig lands in
    # 100-nix-darwin.conf, which sorts after it and would be ignored.
    environment.etc."ssh/ssh_config.d/050-pq-kex.conf".text = ''
      KexAlgorithms ^mlkem768x25519-sha256,sntrup761x25519-sha512
    '';
  };
}

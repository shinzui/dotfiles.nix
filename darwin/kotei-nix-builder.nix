{ lib, pkgs, ... }:

# Pin koteiHostPublicKey from mori://shinzui/kama. This machine is for
# explicit --builders @/etc/nix/kotei-machines requests only.
let
  proxy = import ./gcp-builder-proxy.nix { inherit lib pkgs; } {
    name = "nix-kotei-builder-proxy";
    project = "tan-nb-exp";
    zone = "us-west1-a";
    instance = "nix-builder-kotei";
    tailnetHost = "nix-builder-kotei.tail8ed053.ts.net";
  };
in
{
  environment.systemPackages = [ proxy ];
  environment.etc."ssh/nix-kotei-builder.known_hosts".text = ''
    nix-kotei-builder ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGfskveIH1lNzbWHqVUnwGuntb9d5BgpR+cEzWK/o410
  '';

  environment.etc."ssh/ssh_config.d/202-nix-kotei-builder.conf".text = ''
    Host nix-kotei-builder
      User builder
      IdentityFile /etc/nix/builder_ed25519
      IdentitiesOnly yes
      ProxyCommand ${proxy}/bin/nix-kotei-builder-proxy
      StrictHostKeyChecking yes
      GlobalKnownHostsFile none
      UserKnownHostsFile /etc/ssh/nix-kotei-builder.known_hosts
      ServerAliveInterval 30
      ServerAliveCountMax 10
  '';

  environment.etc."nix/kotei-machines".text = ''
    ssh-ng://builder@nix-kotei-builder x86_64-linux /etc/nix/builder_ed25519 4 1 big-parallel,benchmark,kvm,nixos-test - -
  '';
}

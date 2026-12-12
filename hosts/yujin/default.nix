{ config, lib, ... }:
{
  networking.computerName = "yujin";
  networking.hostName = "yujin";
  age.identityPaths = lib.mkForce [ "/Users/shinzui/.ssh/agenix_ed25519" ];
  age.secrets.mori-kaizen-webhook-secret = {
    file = ../../secrets/mori-kaizen-webhook-secret.age;
    path = "/Users/${config.users.primaryUser}/.config/mori-kaizen/webhook-secret";
    mode = "600";
    owner = config.users.primaryUser;
  };
  home-manager.users.${config.users.primaryUser}.imports = [ ./home.nix ];
}

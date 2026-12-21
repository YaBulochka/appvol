# Evaluation check for the NixOS module, kept out of the flake outputs:
#   nix eval --impure --file nix/module-test.nix
let
  flake = builtins.getFlake (toString ../.);
  lib = flake.inputs.nixpkgs.lib;
  eval =
    extra: lib.nixosSystem {
      system = "x86_64-linux";
      modules = [ flake.nixosModules.appvol { services.appvol.enable = true; } ] ++ extra;
    };
  cfg = eval [];
  withGui = eval [ { services.appvol.withGui = true; } ];
  off = lib.nixosSystem {
    system = "x86_64-linux";
    modules = [ flake.nixosModules.appvol ];
  };
  svc = cfg.config.systemd.user.services.appvold;
  offSvc = off.config.systemd.user.services;
  appvolEtc = builtins.filter (k: lib.hasInfix "appvol" k) (builtins.attrNames cfg.config.environment.etc);
  renderedUnit = cfg.config.systemd.user.units."appvold.service";
  etcDir = cfg.config.environment.etc."systemd/user".source;
in
{
  # The option defaults to the core package, and withGui switches the default.
  corePackage = cfg.config.environment.systemPackages;
  guiPackage = withGui.config.environment.systemPackages;

  # The unit is defined in Nix through systemd.user.services: ExecStart is the
  # absolute store path of the daemon, and wantedBy enables it for the session.
  unitExecStart = svc.serviceConfig.ExecStart;
  unitWantedBy = svc.wantedBy;
  # The unit is rendered by nixpkgs' systemd machinery into the generated
  # /etc/systemd/user directory; check it is there rather than inspecting the
  # text, whose derivation cannot be stringified.
  unitRenders = builtins.hasAttr "appvold.service" cfg.config.systemd.user.units;

  # No environment.etc entries: /etc/systemd/user stays owned by nixpkgs' own
  # systemd module, which is what avoids the ln permission clash.
  appvolEtcEntries = appvolEtc;
  etcDirIsStorePath = lib.hasPrefix "/nix/store" (toString etcDir);

  # Disabled installs neither the package nor the unit.
  disabledAppvol = lib.filter (p: (p.pname or "") == "appvol") off.config.environment.systemPackages;
  disabledSvc = builtins.attrNames offSvc;
  disabledEtc = builtins.filter (k: lib.hasInfix "appvol" k) (builtins.attrNames off.config.environment.etc);
}
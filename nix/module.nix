# The NixOS module: the packages and the user unit.
#
# The daemon drives one desktop session, so it belongs to the user's systemd
# instance, not to the system one: it talks to the session bus, to KWin over
# D-Bus and to pipewire-pulse, and the shortcuts are bound by kglobalacceld
# inside the session.  What the module does is therefore the packaging half:
# the store paths and the unit, defined in Nix through systemd.user.services,
# which installs it through nixpkgs' own systemd machinery.
# ``self`` comes from the flake, so the module finds its own packages without an
# overlay: "services.appvol.enable" works with "inputs.appvol.nixosModules.appvol"
# and nothing else in the configuration.
self: { config, lib, pkgs, ... }:

let
  cfg = config.services.appvol;

  system = pkgs.stdenv.hostPlatform.system;

  # The window, when it is wanted, is the GUI package on top of the core one.
  defaultPackage =
    self.packages.${system}.${if cfg.withGui then "appvol-gui" else "appvol"};

  # The unit starts the daemon out of the core package, which is the one that
  # carries it.  cfg.package is only the window when withGui is on, and the
  # window package has no daemon of its own.
  unitPackage = if cfg.unitPackage == null then self.packages.${system}.appvol else cfg.unitPackage;

in
{
  options.services.appvol = {
    enable = lib.mkEnableOption "appvol, volume control for the audio streams of the focused window";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPackage;
      defaultText = lib.literalExpression "pkgs.appvol, or pkgs.appvol-gui when services.appvol.withGui is true";
      description = "The appvol package to install.";
    };

    unitPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = ''
        The package the unit's ExecStart points at.  It is the core package by
        default, because the daemon lives there.

        Set it when services.appvol.package is a build of your own that carries
        the daemon, so the unit starts that build and not the flake's.
      '';
    };

    withGui = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install appvol-gui, the Qt window for the profiles.  It pulls PySide6 and Kirigami.";
    };

    autoStart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Start the daemon with the graphical session of every user: wantedBy
        renders the graphical-session.target.wants/appvold.service link inside
        the generated /etc/systemd/user directory.  The user's own
        "systemctl --user enable --now appvold" adds the same entry under
        ~/.config/systemd/user, which takes precedence and is harmless.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The unit is defined here, in Nix, and installed through nixpkgs' own
    # systemd machinery.  systemd.user.services puts it into the generated
    # /etc/systemd/user directory -- the one the systemd.user module owns --
    # and wantedBy renders the graphical-session.target.wants link inside that
    # same directory.  Nothing else writes to /etc/systemd/user, so there is no
    # store symlink from /etc and no clash between two writers of the same
    # directory: the "ln: ... Permission denied" that environment.etc entries
    # under /etc/systemd/user can hit cannot occur here.  ExecStart is the
    # absolute store path of the daemon, because systemd does not read PATH.
    systemd.user.services.appvold = {
      description = "appvol daemon (volume of the audio streams of the focused window)";
      documentation = [ "https://github.com/YaBulochka/appvol" ];

      after = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = lib.optionals cfg.autoStart [ "graphical-session.target" ];

      serviceConfig = {
        ExecStart = "${unitPackage}/bin/appvold";
        # Without it, stdout/stderr are block-buffered when journald captures
        # them and the log arrives in bursts.
        Environment = "PYTHONUNBUFFERED=1";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };
  };
}

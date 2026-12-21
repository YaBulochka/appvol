{ config, pkgs, lib, ... }:

let
  # Where appvol comes from. If fork is not merged, use this instead:
  # appvolSrc = "github:bugworm/appvol";
  appvolSrc = "github:YaBulochka/appvol";

  appvol = builtins.getFlake (toString appvolSrc);
in
{
  # The module: the packages, the user unit in /etc/systemd/user and the
  # symlink that starts appvold with the graphical session.
  imports = [ appvol.nixosModules.appvol ];

  services.appvol = {
    enable = true;

    # The Qt window for the profiles.  Drop this line for the daemon and the
    # CLI only, which need neither Qt nor a display.
    withGui = true;
  };

  # Both binaries on the PATH: appvol and appvold from the core package, and
  # appvol-gui from the window one.  The module already puts the selected one
  # there; this adds the other half.
  environment.systemPackages =
    let
      p = appvol.packages.${pkgs.stdenv.hostPlatform.system};
    in
    [ p.appvol p.appvol-gui ];

  # The daemon talks to KWin, pipewire-pulse and kglobalacceld over the session
  # bus, so it stays in the user's systemd instance and no user group, no
  # security wrapper and nothing runs as root. Add this file into your imports
  # in configuration.nix and restart KDE after switching to a new configuration.
  # Bind the keys afterwards in System Settings -> Shortcuts, entry "Appvol",
  # which appears while it runs.
}

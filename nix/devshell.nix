# A shell for working on appvol: the runtime dependencies, the tests and the
# launchers of the checkout, so "bin/appvol --help" runs as it does on a distro.
#
# PySide6 and the QML modules are in as well, so the GUI tests run instead of
# skipping themselves and "bin/appvol-gui" finds the window from the checkout.
{ pkgs }:

let
  env = pkgs.python3.withPackages (
    ps:
    with ps; [
      dbus-python
      pygobject3
      pulsectl
      pyside6
    ]
  );

  # The same QML path the appvol-gui wrapper uses: the KDE packages are wrapped,
  # and the modules live in the derivation a wrapper wraps.
  unwrapped = p: p.unwrapped or p;
  qmlPath = pkgs.lib.makeSearchPath "lib/qt-6/qml" (with pkgs.kdePackages; [
    (unwrapped kirigami)
    qqc2-desktop-style
    sonnet
    qtdeclarative
    breeze-icons
  ]);
in
{
  default = pkgs.mkShell {
    name = "appvol";

    packages = [ env ];

    # Qml from the tree, icons from Breeze, and a session bus for the tests that
    # want one: dbus-launch gives the shell its own, so nothing outside the
    # sandbox is reached.
    QML2_IMPORT_PATH = qmlPath;
    XDG_DATA_DIRS = "${pkgs.kdePackages.breeze-icons}/share/icons";

    shellHook = ''
      echo "appvol dev shell: python $(python -V 2>&1 | cut -d' ' -f2)"
      echo "  python -m unittest discover -s tests -t ."
      echo "  bin/appvol --help      bin/appvold --version      bin/appvol-gui"
    '';
  };
}

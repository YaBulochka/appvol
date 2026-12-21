{ pkgs, self }:
let
  # The version is single-sourced in appvol/__init__.py, as the release script
  # reads it too, so a bump needs no change here.
  version =
    let
      lines = pkgs.lib.splitString "\n" (builtins.readFile ./../appvol/__init__.py);
      match = pkgs.lib.head (
        pkgs.lib.filter (l: builtins.match ''__version__ = "([^"]+)"'' l != null) lines
      );
    in
    if match == null then throw "appvol: cannot read the version from appvol/__init__.py"
    else builtins.elemAt (builtins.match ''__version__ = "([^"]+)"'' match) 0;

  # The source that reaches a build: the Python package, the KWin script, the
  # window's entry and icons, the unit template and the tests.  Nothing else, so
  # a build does not depend on the packaging recipes or the docs images.
  src = pkgs.lib.fileset.toSource {
    root = ./..;
    fileset = pkgs.lib.fileset.unions [
      ./../appvol
      ./../kwin
      ./../desktop
      ./../systemd
      ./../tests
      ./../pyproject.toml
      ./../LICENSE
      ./../README.md
    ];
  };

  # The daemon and the CLI need neither Qt nor a display: dbus-python, PyGObject
  # and pulsectl, as pyproject.toml names them.
  python = pkgs.python3.withPackages (ps: with ps; [ dbus-python pygobject3 pulsectl ]);
  pythonGui = pkgs.python3.withPackages (ps: with ps; [ dbus-python pygobject3 pulsectl pyside6 ]);

  # QML modules the window imports: Kirigami draws the window, qqc2-desktop-style
  # is the org.kde.desktop control style it asks for, qtdeclarative the QtQuick
  # modules and breeze-icons the icon names.
  #
  # The KDE packages are wrapped for their command line tools, and a wrapper has
  # no lib/qt-6/qml of its own: the modules live in the derivation it wraps.
  # ``unwrapped`` is what the import path has to name, so it is taken when a
  # package offers it and the package itself otherwise.
  unwrapped = p: p.unwrapped or p;
  # sonnet is not drawn by the window; the Breeze control style reaches for
  # org.kde.sonnet from its CheckIndicator, and the engine refuses to load the
  # component when the module is missing.
  qmlDeps = with pkgs.kdePackages; [
    (unwrapped kirigami)
    qqc2-desktop-style
    sonnet
    qtdeclarative
    breeze-icons
  ];
  qmlPath = pkgs.lib.makeSearchPath "lib/qt-6/qml" qmlDeps;
  iconTheme = "${pkgs.kdePackages.breeze-icons}/share/icons";

  core = pkgs.stdenv.mkDerivation {
    pname = "appvol";
    inherit version src;

    nativeBuildInputs = [ pkgs.makeWrapper ];

    installPhase = ''
      runHook preInstall

      # The modules are imported through PYTHONPATH: the tree is a plain package
      # directory, so nothing has to be built or installed into site-packages.
      install -d $out/lib/appvol
      cp -r appvol $out/lib/appvol/
      find $out -name __pycache__ -type d -prune -exec rm -rf {} +

      # The daemon looks for the KWin script in the XDG data directories, which is
      # where a package install keeps it; the wrapper below adds $out/share to them.
      install -Dm644 kwin/appvol.js $out/share/appvol/appvol.js

      install -d $out/bin
      makeWrapper ${python}/bin/python $out/bin/appvol \
        --add-flags "-m appvol.cli" \
        --prefix PYTHONPATH : "$out/lib/appvol" \
        --prefix XDG_DATA_DIRS : "$out/share"
      makeWrapper ${python}/bin/python $out/bin/appvold \
        --add-flags "-m appvol.daemon" \
        --prefix PYTHONPATH : "$out/lib/appvol" \
        --prefix XDG_DATA_DIRS : "$out/share"

      # The unit is rendered like the pacman package renders it: systemd does not
      # read the user's PATH, so ExecStart has to be absolute.
      install -d $out/lib/systemd/user
      sed "s|@APPVOLD@|$out/bin/appvold|" systemd/appvold.service.in \
        >$out/lib/systemd/user/appvold.service

      runHook postInstall
    '';

    meta = {
      description = "Volume control for the audio streams of the focused window (KDE Plasma 6 on Wayland)";
      homepage = "https://github.com/YaBulochka/appvol";
      license = pkgs.lib.licenses.mit;
      mainProgram = "appvol";
      platforms = [ "x86_64-linux" "aarch64-linux" ];
    };
  };

  gui = pkgs.stdenv.mkDerivation {
    pname = "appvol-gui";
    inherit version src;

    nativeBuildInputs = [ pkgs.makeWrapper ];

    installPhase = ''
      runHook preInstall

      install -d $out/lib/appvol-gui
      cp -r appvol $out/lib/appvol-gui/
      find $out -name __pycache__ -type d -prune -exec rm -rf {} +

      install -Dm644 desktop/icons/hicolor/scalable/apps/appvol.svg \
        $out/share/icons/hicolor/scalable/apps/appvol.svg
      install -d $out/share/applications
      sed "s|@APPVOL_GUI@|$out/bin/appvol-gui|g" desktop/org.appvol.gui.desktop.in \
        >$out/share/applications/org.appvol.gui.desktop

      makeWrapper ${pythonGui}/bin/python $out/bin/appvol-gui \
        --add-flags "-m appvol.gui" \
        --prefix PYTHONPATH : "$out/lib/appvol-gui" \
        --prefix QML2_IMPORT_PATH : "${qmlPath}" \
        --prefix XDG_DATA_DIRS : "${iconTheme}:$out/share"

      runHook postInstall
    '';

    meta = core.meta // {
      description = "Qt-based configurator for appvol (PySide6 and Kirigami)";
      mainProgram = "appvol-gui";
    };
  };
in
{
  default = core;
  appvol = core;
  appvol-gui = gui;
  # Both, for a machine that wants the window too.
  full = pkgs.symlinkJoin {
    name = "appvol-${version}";
    paths = [ core gui ];
  };
}

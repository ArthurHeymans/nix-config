{
  lib,
  pkgs,
  inputs,
  osConfig,
  ...
}:
let
  ecaConfig = import ./eca-config.nix;
  ecaConfigJson =
    pkgs.runCommand "eca-config.json"
      {
        nativeBuildInputs = [ pkgs.jq ];
      }
      ''
        echo '${builtins.toJSON ecaConfig}' | ${pkgs.jq}/bin/jq '.' > $out
      '';

  # EWM supports the author's GTK-based PGTK build and their native Wayland
  # backend.  Use the latter for both the Doom and plain-Emacs EWM sessions.
  pwaylEmacsBase = pkgs.emacs31.override {
    withX = false;
    withCairo = false;
    withGTK3 = false;
    withPgtk = false;
    withXwidgets = false;
    withToolkitScrollBars = false;
  };
  emacsPackage = pwaylEmacsBase.overrideAttrs (old: {
    src = inputs.emacs-wayland;
    # The Wayland branch already includes these Tramp, Flymake and directory-local
    # security fixes (including the follow-up directory-local regression fix).
    patches =
      lib.filter (
        patch:
        !(lib.any (name: lib.hasSuffix "-${name}.patch" (toString patch)) [
          "CVE-2026-108976"
          "CVE-2024-53920"
          "fix-arbitrary-code-execution-in-dot-dir-locals-dot-el-handling"
          "fix-regression-after--fix-arbitrary-code-execution-in-dot-dir-locals-dot-el-handling"
        ])
      ) (old.patches or [ ])
      ++ [
        # Refresh EWM's server-repeat patch for the upstream v8 seat and
        # axis_value120 handler, preserving compositor-driven key repetition.
        ./pwayl-server-repeat.patch
      ];
    configureFlags =
      lib.filter (
        flag:
        !lib.elem flag [
          "--without-gif"
          "--without-jpeg"
          "--without-png"
          "--without-tiff"
        ]
      ) (old.configureFlags or [ ])
      ++ [
        "--with-rsvg"
        "--with-pwayl"
        "--with-skia"
        "--with-gif"
        "--with-jpeg"
        "--with-png"
        "--with-tiff"
      ];
    buildInputs =
      (old.buildInputs or [ ])
      ++ (with pkgs; [
        fontconfig
        freetype
        giflib
        libjpeg
        libpng
        libtiff
        librsvg
        skia
        libepoxy
        libgbm
        libdrm
        wayland
        wayland-protocols
        libxkbcommon
      ]);
    nativeBuildInputs =
      (old.nativeBuildInputs or [ ])
      ++ (with pkgs; [
        autoconf
        automake
        wayland-scanner
      ]);
    preConfigure = (old.preConfigure or "") + ''
      ./autogen.sh
    '';
  });
in
{
  home.file.".config/eca/config.json".source = ecaConfigJson;
  home.file.".gnus".source = ./.gnus;
  home.packages = with pkgs; [
    alsa-utils # emacs sound broken
    ispell
    (aspellWithDicts (
      dicts: with dicts; [
        en
        nl
        fr
      ]
    ))
    hunspell
    hunspellDicts.nl_nl
    hunspellDicts.en-us
    hunspellDicts.fr-any
    delta
    graphviz # DOT for org-roam
    hugo
    mu
    isync
    # NonGNU ELPA archive/build tooling.
    bubblewrap
    discount
    imagemagick
    lzip
    clang-tools
    emacs-all-the-icons-fonts
    emacs-lsp-booster
    # mcp-proxy 0.13 requires the MCP 1.x API.
    (mcp-proxy.override {
      python3Packages = pkgs.python3Packages // {
        mcp = pkgs.python3Packages.mcp_1;
      };
    })
    sshfs
    taplo # toml lsp
    vscode-langservers-extracted # json lsp
    yaml-language-server # yaml lsp
    verible # SystemVerilog lsp, lint and format
    vhdl-ls # VHDL lsp
    guile
    fd
    nodejs
    ffmpeg # for encoding sound
    uv # for MCP server fetch
    unzip
    # Remove when the Clang 23 fixes in nixpkgs #607236 reach nixos-unstable.
    (unar.override {
      gnustep-base = gnustep-base.overrideAttrs (old: {
        patches = old.patches ++ [
          (fetchpatch {
            url = "https://github.com/gnustep/libs-base/commit/bace6f54fd5fb882cb3adc79c87cc82d5c6d9c70.patch";
            hash = "sha256-+dYOpMulyB2A4O2yILrE0EhrerEmhmN1jY4xwgdxcYo=";
          })
          (fetchpatch {
            url = "https://github.com/gnustep/libs-base/commit/4a61eee44f537e5f83f68d447c29a6e5b6e40fdc.patch";
            hash = "sha256-f3v4JxHnUnIoyfecXx4B051OKyWXLLpHrUZbP9N4WYI=";
          })
        ];
      });
    })
    socat
    dtach
    abduco
    poppler-utils
    vips
    tmux
  ];

  programs.doom-emacs = {
    enable = true;
    emacs = emacsPackage;
    doomDir = inputs.doom-config;
    tangleArgs = ".";
    provideEmacs = false;
    extraPackages = epkgs: [
      epkgs.treesit-grammars.with-all-grammars
      epkgs.mu4e
      epkgs.vterm
      epkgs.ghostel
      osConfig.programs.ewm.ewmPackage
      epkgs.pdf-tools
    ];
    emacsPackageOverrides =
      eself: esuper:
      let
        # Fix packages using deprecated cl macros (defun*, loop, etc.)
        # These need cl-lib equivalents (cl-defun, cl-loop, etc.)
        fixDeprecatedCl =
          pkg:
          pkg.overrideAttrs (attrs: {
            postPatch = (attrs.postPatch or "") + ''
              # Replace deprecated cl macros with cl-lib equivalents
              find . -name "*.el" -exec sed -i \
                -e 's/(defun\*/(cl-defun/g' \
                -e 's/(defmacro\*/(cl-defmacro/g' \
                -e 's/(loop /(cl-loop /g' \
                -e 's/(return /(cl-return /g' \
                {} \;
              # Add (require 'cl-lib) to main elisp files
              for f in *.el; do
                if [ -f "$f" ]; then
                  sed -i '1s/^/(require '"'"'cl-lib)\n/' "$f" || true
                fi
              done
            '';
          });
      in
      {
        # Straight's :build (:not autoloads) is unsupported by Unstraightened.
        # Build vc-jj without autoloads; config.org loads it explicitly after vc.
        vc-jj = esuper.trivialBuild {
          pname = "vc-jj";
          version = "9999snapshot1";
          src = builtins.path {
            name = "vc-jj.el";
            path = "${
              builtins.fetchGit {
                url = "https://codeberg.org/avph/vc-jj.el.git";
                rev = "5a0c11cfc13d97cc8fdf23f9c6e0d9b483211a87";
                ref = "HEAD";
                allRefs = true;
              }
            }/vc-jj.el";
          };
        };
        gptel-forge-prs = esuper.gptel-forge-prs.overrideAttrs (attrs: {
          nativeBuildInputs = (attrs.nativeBuildInputs or [ ]) ++ [ pkgs.git ];
        });
        # tramp-rpc depends on msgpack (version "0" declared in Package-Requires).
        # Ensure msgpack is available from melpaPackages during build.
        tramp-rpc = esuper.tramp-rpc.overrideAttrs (attrs: {
          packageRequires = (attrs.packageRequires or [ ]) ++ [ eself.msgpack ];
        });
        # Fix packages using deprecated defun* from cl package
        elnode = fixDeprecatedCl esuper.elnode;
        creole = fixDeprecatedCl esuper.creole;
        fakir = fixDeprecatedCl esuper.fakir;
        web = fixDeprecatedCl esuper.web;
        kv = fixDeprecatedCl esuper.kv;
        db = fixDeprecatedCl esuper.db;
      };
  };

  xdg.desktopEntries.doom-emacs = {
    name = "Doom Emacs";
    comment = "Edit text with Doom Emacs";
    exec = "doom-emacs %F";
    icon = ./gnarly.png;
    categories = [
      "Development"
      "TextEditor"
    ];
    mimeType = [
      "text/english"
      "text/plain"
      "text/x-makefile"
      "text/x-c++hdr"
      "text/x-c++src"
      "text/x-chdr"
      "text/x-csrc"
      "text/x-java"
      "text/x-moc"
      "text/x-pascal"
      "text/x-tcl"
      "text/x-tex"
      "application/x-shellscript"
      "text/x-c"
      "text/x-c++"
    ];
  };

  xdg.desktopEntries.org-protocol = {
    name = "org-protocol";
    comment = "Handle org-protocol";
    exec = "emacsclient -- %u";
    #terminal = "false";
    mimeType = [ "x-scheme-handler/org-protocol" ];
  };

  # separate emacs for toying around with doom without nix in the mix
  programs.emacs = {
    enable = true;
    package = emacsPackage;
    extraPackages = epkgs: [
      epkgs.treesit-grammars.with-all-grammars
      epkgs.mu4e
      epkgs.vterm
      epkgs.ghostel
      osConfig.programs.ewm.ewmPackage
      epkgs.pdf-tools
    ];
  };

  # XDG portal config for ewm
  xdg.portal = {
    enable = true;
    config = {
      ewm = {
        default = "gnome;gtk";
        "org.freedesktop.impl.portal.Access" = "gtk";
        "org.freedesktop.impl.portal.Notification" = "gtk";
        "org.freedesktop.impl.portal.Secret" = "gnome-keyring";
      };
    };
  };
}

{
  pkgs,
  inputs,
  lib,
}:
let
  antigravityCli = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli;
  sourceVersion =
    (builtins.fromJSON (builtins.readFile (inputs.t3code-src + "/apps/server/package.json"))).version;
  t3codeVersion = "${sourceVersion}-everythingarthur.${builtins.substring 0 8 inputs.t3code-src.rev}";
  # The pinned pnpm resolves this catalog override differently from the
  # version that wrote the lockfile. Use the exact locked specifier in both phases.
  syncUndici = ''
    substituteInPlace apps/server/package.json --replace-fail '"undici": "catalog:"' '"undici": "8.12.4"'
  '';
  t3codeUnwrapped = pkgs.t3code.unwrapped.overrideAttrs (
    finalAttrs: previousAttrs: {
      version = t3codeVersion;
      src = inputs.t3code-src;

      # Upstream now uses the numeric loopback address without nixpkgs' patch.
      postPatch =
        (lib.replaceStrings [ "--replace-fail 'const host" ] [ "--replace-warn 'const host" ]
          previousAttrs.postPatch
        )
        + syncUndici
        + ''
          # Embed the public production Connect settings in the CLI and desktop builds.
          cp .env.example .env
        '';

      pnpmDeps = pkgs.fetchPnpmDeps {
        inherit (finalAttrs)
          pname
          version
          src
          pnpmWorkspaces
          ;
        pnpm = pkgs.pnpm_12;
        fetcherVersion = 5;
        postPatch = syncUndici;
        hash = "sha256-BOXiyB77KQ1Yp7/v5T50ptvXt66pxukpJD49RAS7X/k=";
      };
    }
  );
  t3codeResourceMonitor = pkgs.t3code.resourceMonitor.overrideAttrs {
    version = t3codeVersion;
    src = inputs.t3code-src;
    cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";
  };
  t3code = pkgs.t3code.override {
    enableJujutsu = true;
    t3code-unwrapped = t3codeUnwrapped;
    t3code-resource-monitor = t3codeResourceMonitor;
  };
  # T3 downloads its headless browser at runtime, outside autoPatchelf's reach.
  # Keep its libraries local to T3 and inherited by the browser subprocesses.
  browserLibraryPath = lib.makeLibraryPath (
    with pkgs;
    [
      glib
      nspr
      nss
      atk
      at-spi2-atk
      dbus
      libX11
      libXcomposite
      libXdamage
      libXext
      libXfixes
      libXrandr
      libgbm
      expat
      libxcb
      libxkbcommon
      systemd
      alsa-lib
      at-spi2-core
    ]
  );
in
if pkgs.stdenv.hostPlatform.isLinux then
  pkgs.symlinkJoin {
    name = "t3code-${t3codeVersion}";
    paths = [ t3code ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      for program in t3 t3code-desktop; do
        rm "$out/bin/$program"
        makeWrapper "${t3code}/bin/$program" "$out/bin/$program" \
          --prefix PATH : ${lib.escapeShellArg (lib.makeBinPath [ antigravityCli ])} \
          --prefix LD_LIBRARY_PATH : ${lib.escapeShellArg browserLibraryPath}
      done
    '';
    inherit (t3code) meta passthru;
  }
else
  t3code

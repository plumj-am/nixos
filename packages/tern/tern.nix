{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
      inherit (lib.attrsets) attrNames getLib;
      inherit (lib.strings) concatStringsSep makeLibraryPath;

      # Tern is a closed-beta Stencil Labs product. There is no public source
      # or download URL yet (build.stencil.so is auth-gated).
      version = "0.9.61";

      # The platforms do not ship the same thing:
      #
      # - x86_64-linux: a tar.gz holding `tern/tern`, the TUI binary. Most of
      #   its dependencies are dlopen()'d, so the derivation fixes the rpath.
      # - aarch64-darwin: a zip holding `Tern.app`, the signed app bundle
      #   (daemon, LaunchAgents/Daemons, nested tray app). There is no separate
      #   macOS CLI archive.
      #
      # For a new release:
      /*
         nix-store --add-fixed sha256 ~/Downloads/Tern-<version>-<platform>.{tar.gz,zip}

         sudo ln -sfn <PATH> /nix/var/nix/gcroots/per-user/$(id -u)/tern-<platform>

         nix hash file --type sha256 --sri ~/Downloads/Tern-<version>-<platform>.{tar.gz,zip}
      */
      #
      # then update version and the release's file and hash below.
      #
      # A running Tern pins the old version. To retire an old session:
      # - `pkill -f tern` isn't necessary
      # - close every old-version window first (an open one respawns its own
      #   daemon from the old store path)
      # - launch Tern fresh
      # - run "Restart session daemon" from a new-version window
      releases = {
        x86_64-linux = {
          file = "Tern-${version}-linux-x86_64.tar.gz";
          hash = "sha256-1aBlSNBtQVUuE06mns/UOLn4SsMArVJInf+ZjN9xWQ8=";
        };
        aarch64-darwin = {
          file = "Tern-${version}-macos-arm64.zip";
          hash = "sha256-x8FWrf+xGMSUIEoVfxXTmI1qYR0SNYawrGUYSx8IfaQ=";
        };
      };

      # DT_NEEDED holds only libc/libm/libdl/libpthread/librt/libutil/libgcc_s,
      # plus libstdc++ (0.4.0+); everything else is dlopen()'d, so autoPatchelf
      # misses it. This set comes from `strings` on the binary, diffed against
      # the previous release: wgpu's Vulkan/EGL chain, Wayland/X11 (0.5.0,
      # STENCIL_DISPLAY_SERVER; libxkbcommon covers its x11 lib), WebKitGTK/
      # WPEWebKit, pipewire, libpulse-simple (0.7.0), and libpulse/libasound
      # (0.9.61, for live voice device listing). libX11 itself arrives
      # via webkitgtk_4_1 through libsoup and gtk3's X11 backend.
      runtimeLibs = with pkgs; [
        stdenv.cc.cc.lib
        vulkan-loader
        libglvnd
        wayland
        libxkbcommon
        libxcb
        glib
        gtk3
        webkitgtk_4_1
        libwpe
        libwpe-fdo
        # tern dlopens libpipewire for screen sharing itself, so the library has
        # to be reachable, not just the daemon.
        pipewire
        # tern dlopens libpulse-simple.so.0 itself as of 0.7.0 (PulseAudio simple
        # API), so it has to be reachable too. 0.9.61 also dlopens libpulse.so.0
        # (pa_context, for source listing) and libasound.so.2 (snd_device_name_hint).
        libpulseaudio
        alsa-lib
      ];

      # Programs tern runs at runtime: LD_LIBRARY_PATH cannot
      # supply a program, so these need PATH, not an rpath
      # entry:
      #
      # zenity - the file/save/confirmation dialogs; without it tern reports "no dialog tool (install zenity or kdialog)"
      # glib   - gsettings, for the desktop clock setting (it lives in glib.bin; plain `glib` has no bin/ at all).
      #          0.9.30 dropped its gdbus call (Reveal in File Manager now asks the file manager over the portal)
      # perf   - drives the `perf since` marks
      runtimePrograms = with pkgs; [
        zenity
        glib.bin
        perf
      ];

      # WebKitGTK's TLS backend is a GIO module that libsoup dlopens, and
      # neither webkitgtk nor libsoup carries glib-networking -- without it the
      # browser block cannot make https requests.
      #
      # tern reads the org.gnome.desktop.interface schema itself, so the desktop
      # schemas must be on XDG_DATA_DIRS or the read fails and the settings fall
      # back to tern's own defaults.
      #
      # WebKitGTK plays media through gstreamer; without the plugin path it
      # cannot find a decoder.
      webkitRuntimeEnv = with pkgs; [
        "--prefix GIO_EXTRA_MODULES : ${glib-networking}/lib/gio/modules"
        "--prefix XDG_DATA_DIRS : ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}"
        "--prefix GST_PLUGIN_SYSTEM_PATH_1_0 : ${getLib gst_all_1.gst-plugins-base}/lib/gstreamer-1.0"
      ];

      runtimeLibraryPath = makeLibraryPath runtimeLibs;

      # Linux: the tarball holds `tern/tern`. Fix the interpreter and rpath
      # before wrapping, then expose the runtime programs and the WebKit
      # environment the TUI needs.
      linuxInstallPhase = ''
        runHook preInstall

        # unpackPhase sets sourceRoot=tern, so cwd is already the tarball's
        # tern/ directory and the only file in it is ./tern.
        appDir="$out/opt/tern"
        mkdir -p "$appDir" "$out/bin"
        cp -a . "$appDir/"
        chmod -R u+w "$appDir"

        # Before the wrapper, so strip sees a real file.
        strip --strip-unneeded "$appDir/tern" || true

        rpath="${runtimeLibraryPath}:\''$ORIGIN/../lib:\''$ORIGIN"
        patchelf --set-rpath "$rpath" "$appDir/tern"
        patchelf --set-interpreter "${pkgs.stdenv.cc.bintools.dynamicLinker}" "$appDir/tern"

        # Runtime programs and WebKit environment.
        makeWrapper "$appDir/tern" "$out/bin/tern" \
          --prefix LD_LIBRARY_PATH : "${runtimeLibraryPath}" \
          --prefix PATH : "${lib.makeBinPath runtimePrograms}" \
          ${concatStringsSep " " webkitRuntimeEnv}

        runHook postInstall
      '';

      # Darwin: the zip holds a signed `Tern.app`; nothing to link or patch.
      # The bundle carries its own daemon and tray helper, and macOS finds
      # them relative to the executable, so only the location matters.
      darwinInstallPhase = ''
        runHook preInstall

        # stdenv opens tar and the compressors, but has no zip unpack hook.
        unzip -q "$src"

        mkdir -p "$out/Applications" "$out/bin"
        cp -a "Tern.app" "$out/Applications/"
        chmod -R u+w "$out/Applications/Tern.app"

        # Contents/MacOS/tern is the bundle executable and also answers the
        # CLI-style arguments (`tern ctl`, `--version`). A symlink leaves the
        # signed file alone, unlike copying it into bin/.
        ln -s "$out/Applications/Tern.app/Contents/MacOS/tern" "$out/bin/tern"

        runHook postInstall
      '';

      inherit (import ../_lib.nix { inherit lib pkgs; }) markUnfree requireFile;

    in
    {
      packages.tern =
        let
          fail = msg: throw "tern: ${msg}";
          release = releases.${system} or { };

          drv = pkgs.stdenvNoCC.mkDerivation {
            pname = "tern";
            inherit version;

            src =
              if releases ? "${system}" then
                requireFile {
                  name = release.file;
                  inherit (release) hash;
                  message = ''
                    Tern is a closed-beta release and there is no public download URL.

                    Add ${release.file} to the store, flat, then make it a GC root:

                      nix-store --add-fixed sha256 ~/Downloads/${release.file}

                      sudo ln --symbolic --force --no-dereference \
                        <PATH> /nix/var/nix/gcroots/per-user/$(id --user)/tern-${system}
                  '';
                }
              else
                fail "no archive for ${system} (packaged: ${concatStringsSep ", " <| attrNames releases})";

            nativeBuildInputs =
              if pkgs.stdenv.hostPlatform.isDarwin then
                [ pkgs.unzip ]
              else
                [
                  pkgs.makeWrapper
                  pkgs.patchelf
                  pkgs.binutils
                ];

            dontConfigure = true;
            dontBuild = true;
            # Strip stays on for a future release that ships symbols.
            # dontPatchELF keeps fixupPhase from rewriting the RPATH set below;
            # autoPatchelf has nothing to do, since everything outside
            # libc/libstdc++ is dlopen()'d.
            dontPatchELF = true;

            # Darwin: fixupPhase has nothing to normalize (no shebangs, man pages,
            # desktop files), and its default strip rewrites the Mach-O, which
            # invalidates the signature the bundle ships (arm64 kills unsigned
            # binaries). `dontFixup` skips the whole phase, strip included; do
            # not add `dontStrip` here.
            dontFixup = pkgs.stdenv.hostPlatform.isDarwin;

            # stdenv cannot open zips; the darwin installPhase does it.
            dontUnpack = pkgs.stdenv.hostPlatform.isDarwin;

            installPhase = if pkgs.stdenv.hostPlatform.isDarwin then darwinInstallPhase else linuxInstallPhase;

            meta = {
              description = "Rust-native, Kitty-compatible terminal multiplexer";
              homepage = "https://stencil.so/tern";
              mainProgram = "tern";
              platforms = attrNames releases;
              sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
            };
          };
        in
        markUnfree drv;
    };
}

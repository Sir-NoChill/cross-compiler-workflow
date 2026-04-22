{
  description = "Clang-based cross-compilation toolchain setup script";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # Minimum LLVM version the script requires.  nixpkgs-unstable ships
        # LLVM 19+ so this is always satisfied; change if you pin an older
        # nixpkgs channel.
        llvmPkgs = pkgs.llvmPackages_19;

        # Runtime tools the script needs at *execution* time
        runtimeDeps = with pkgs; [
          llvmPkgs.clang        # clang / clang++
          llvmPkgs.lld          # ld.lld
          llvmPkgs.llvm         # llvm-ar, llvm-readelf, llvm-objdump, ...
          binutils              # ar (for unpacking .deb archives)
          gzip                  # decompressing Packages.gz
          python3               # lib/fix_symlinks.py
          curl                  # downloading Debian packages
          gnutar                # extracting data.tar.* from .deb files
        ];

        # Extra tools useful while developing or testing
        devDeps = with pkgs; [
          # QEMU user-mode emulators for runtime verification
          qemu                  # includes qemu-arm, qemu-aarch64, qemu-riscv64

          # Tools needed to build the RISC-V GNU toolchain from source
          gcc
          gnumake
          bison
          flex
          texinfo
          gawk
          libmpc
          gmp
          mpfr

          # Newlib build (bare-metal ARM / RISC-V)
          autoconf
          automake

          # Convenience
          bash
          file
          which
        ];

        # The setup_cross_clang package: the full script tree copied into
        # the Nix store and wrapped so `setup-cross-clang` is on PATH.
        package = pkgs.stdenv.mkDerivation {
          pname = "setup-cross-clang";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = [ pkgs.makeWrapper ];
          buildInputs = runtimeDeps;

          # No compilation step -- just copy the script tree
          dontBuild = true;

          installPhase = ''
            mkdir -p $out/share/setup-cross-clang
            cp -r . $out/share/setup-cross-clang/
            chmod -R a+rX $out/share/setup-cross-clang

            mkdir -p $out/bin
            makeWrapper $out/share/setup-cross-clang/setup_cross_clang.sh \
              $out/bin/setup-cross-clang \
              --prefix PATH : ${pkgs.lib.makeBinPath runtimeDeps}
          '';

          meta = with pkgs.lib; {
            description = "Single-script clang cross-compiler toolchain setup";
            longDescription = ''
              Downloads a minimal Debian sysroot for the requested target
              architecture and emits thin clang wrapper scripts so you can
              immediately cross-compile C and C++ without any manual toolchain
              assembly.
            '';
            license = licenses.mit;
            platforms = platforms.linux ++ platforms.darwin;
            mainProgram = "setup-cross-clang";
          };
        };

      in {
        # `nix build` -- produces the script package
        packages.default = package;

        # `nix run . -- armv7` -- run setup_cross_clang.sh directly
        apps.default = {
          type = "app";
          program = "${package}/bin/setup-cross-clang";
        };

        # `nix develop` -- drops into a shell with all prerequisites
        devShells.default = pkgs.mkShell {
          packages = runtimeDeps ++ devDeps;

          shellHook = ''
            echo "setup-cross-clang dev shell"
            echo "  clang:          $(clang --version | head -1)"
            echo "  ld.lld:         $(ld.lld --version | head -1)"
            echo "  qemu-arm:       $(qemu-arm --version 2>/dev/null | head -1 || echo 'not found')"
            echo ""
            echo "Usage:  bash setup_cross_clang.sh <target>"
            echo "Tests:  bash tests/run_tests.sh"
          '';
        };

        # Minimal shell -- just what the script needs to run
        devShells.minimal = pkgs.mkShell {
          packages = runtimeDeps;
        };
      }
    );
}

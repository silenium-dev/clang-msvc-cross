{
  description = "A very basic flake";

  inputs = {
    nixpkgs = {
      url = "github:nixos/nixpkgs?ref=nixos-unstable";
    };
  };

  outputs = { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config = {
          allowUnfree = true;
        };
      };
    in
    {
      packages.x86_64-linux = rec {
        msvc-dl-cache = pkgs.stdenvNoCC.mkDerivation
          {
            pname = "msvc-dl-cache";
            version = "18.0";

            src = pkgs.fetchgit {
              name = "msvc-wine";
              url = "https://github.com/mstorsjo/msvc-wine.git";
              rev = "78a2885525c73d693db5377a51de9b59df390bac";
              hash = "sha256-L/6CuNxyRrD3dyr7A9ZZPkUXrv9imDjP39pBdsNO7OM=";
              deepClone = false;
            };

            nativeBuildInputs = with pkgs; [
              python3
              msitools
              cacert
            ];

            buildPhase = ''
              mkdir -p ./msvc-cache
              python3 ./vsdownload.py --accept-license --msvc-version 18.0 --sdk-version 10.0.26100 --only-download --save-manifest --cache ./msvc-cache
            '';

            installPhase = ''
              cp -a ./msvc-cache $out
              cp ./18.4.0.manifest $out/18.4.0.manifest
              echo "$out"
              ls -lA $out
            '';

            outputHashAlgo = "sha256";
            outputHashMode = "recursive";
            outputHash = "sha256-jjSqhG/w26/NSBKV+XpQUP0uN/cGbBQmLfp67DQvPQA=";
          };

        msvc-env = pkgs.stdenvNoCC.mkDerivation {
          pname = "msvc-env";
          version = "18";

          src = pkgs.fetchgit {
            name = "msvc-wine";
            url = "https://github.com/mstorsjo/msvc-wine.git";
            rev = "78a2885525c73d693db5377a51de9b59df390bac";
            hash = "sha256-L/6CuNxyRrD3dyr7A9ZZPkUXrv9imDjP39pBdsNO7OM=";
            deepClone = false;
          };

          postUnpack = ''
            patchShebangs .
          '';

          nativeBuildInputs = with pkgs; [
            python3
            wineWow64Packages.staging
            msitools
            cacert
            samba
            git
            msvc-dl-cache
            perl
            unzip
          ];

          buildPhase = ''
            mkdir -p ./msvc-out
            python3 ./vsdownload.py --accept-license --msvc-version 18.0 --sdk-version 10.0.26100 --cache ${msvc-dl-cache} --manifest ${msvc-dl-cache}/18.4.0.manifest --dest ./msvc-out
          '';

          installPhase = ''
            mkdir -p $out
            cp -a ./msvc-out $out/msvc
            ls -lA $out

            export WINEPREFIX=$TMPDIR/.wine
            mkdir -p "$WINEPREFIX"
            bash -x ./install.sh $out/msvc

            cp -a msvcenv-native.sh $out/msvcenv-native.sh
            sed -i 's,/usr/bin/env,,g' $out/msvcenv-native.sh
          '';
        };

        default = pkgs.stdenvNoCC.mkDerivation {
          pname = "hello-msvc";
          version = "0.1.0";

          nativeBuildInputs = with pkgs; [
            llvmPackages_latest.clang-unwrapped
            llvmPackages_latest.clang-tools
            llvmPackages_latest.lld
            llvmPackages_latest.bintools
            meson
            ninja
            git
            p7zip
            msvc-env
          ];

          src = ./.;

          configurePhase =
            let
#              targetArch = "x86_64";
              targetArch = "aarch64";
              targetMachine =
                if targetArch == "x86_64" then "x64"
                else if targetArch == "aarch64" then "arm64"
                else throw "unsupported target architecture ${targetArch}";
            in
            ''
              cat > cross.ini << EOF
              [binaries]
              c = 'clang-cl'
              c_ld = 'lld-link'
              cpp = 'clang-cl'
              cpp_ld = 'lld-link'
              ar = 'llvm-ar'
              strip = 'llvm-strip'

              [built-in options]
              c_args = ['--target=${targetArch}-windows-msvc', '/vctoolsdir', '${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion', '14.50.35717', '/winsdkdir', '${msvc-env}/msvc/Windows Kits/10', '/winsdkversion', '10.0.26100.0', '/EHs', '-gdwarf']
              cpp_args = ['--target=${targetArch}-windows-msvc', '/vctoolsdir', '${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion', '14.50.35717', '/winsdkdir', '${msvc-env}/msvc/Windows Kits/10', '/winsdkversion', '10.0.26100.0', '/EHs', '-gdwarf']
              c_link_args = ['/MACHINE:${targetMachine}', '/vctoolsdir:${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion:14.50.35717', '/winsdkdir:${msvc-env}/msvc/Windows Kits/10', '/winsdkversion:10.0.26100.0']
              cpp_link_args = ['/MACHINE:${targetMachine}', '/vctoolsdir:${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion:14.50.35717', '/winsdkdir:${msvc-env}/msvc/Windows Kits/10', '/winsdkversion:10.0.26100.0']

              [host_machine]
              system = 'windows'
              cpu_family = '${targetArch}'
              cpu = '${targetArch}'
              endian = 'little'
              EOF

              cat cross.ini
              BIN=${msvc-env}/msvc/bin/x64 . ${msvc-env}/msvcenv-native.sh
              meson setup --buildtype plain --prefix $out buildDir --cross-file cross.ini || cat buildDir/meson-logs/meson-log.txt
              cd buildDir
            '';

          installPhase = ''
            meson install
          '';
        };
      };
    };
}

{
  description = "LLVM MSVC build environment";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=fe416aaedd397cacb33a610b33d60ff2b431b127";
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
      msvc-dl-cache = pkgs.stdenvNoCC.mkDerivation
        {
          pname = "msvc-dl-cache";
          version = "18.4.1";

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
            python3 ./vsdownload.py --msvc-version 18.0 --sdk-version 10.0.26100 --accept-license --only-download --manifest "${./18.4.1.manifest}" --cache ./msvc-cache
          '';

          installPhase = ''
            cp -a ./msvc-cache $out
            echo "$out"
            ls -lA $out
          '';

          outputHashAlgo = "sha256";
          outputHashMode = "recursive";
          outputHash = "sha256-DWzeLHhWnI/qv3RevS5veZFQ4+ND+TAy/1j6fxhMB9w=";
        };

      msvc-env = pkgs.stdenvNoCC.mkDerivation {
        pname = "msvc-env";
        version = "18.4.1";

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
          python3 ./vsdownload.py --accept-license --msvc-version 18.0 --sdk-version 10.0.26100 --cache ${msvc-dl-cache} --manifest ${./18.4.1.manifest} --dest ./msvc-out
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
    in
    rec {
      packages = {
        x86_64-linux = {
          pkgsCross = {
            x86_64-windows = {
              inherit msvc-env;
              default = lib.mkDerivation "x86_64" {
                pname = "hello-msvc";
                version = "0.1.0";

                src = ./.;

                configurePhase = ''
                  meson setup --buildtype plain --prefix $out buildDir --cross-file $CROSS_FILE || cat buildDir/meson-logs/meson-log.txt
                  cd buildDir
                '';

                installPhase = ''
                  meson install
                '';
              };
            };
            aarch64-windows = {
              inherit msvc-env;
              default = lib.mkDerivation "aarch64" {
                pname = "hello-msvc";
                version = "0.1.0";

                src = ./.;

                configurePhase = ''
                  meson setup --buildtype plain --prefix $out buildDir --cross-file $CROSS_FILE || cat buildDir/meson-logs/meson-log.txt
                  cd buildDir
                '';

                installPhase = ''
                  meson install
                '';
              };
            };
          };
        };
      };
      lib = rec {
        writeCrossFile = msvc-env: targetArch:
          let
            targetMachine =
              if targetArch == "x86_64" then "x64"
              else if targetArch == "aarch64" then "arm64"
              else throw "unsupported target architecture ${targetArch}";
            msvcVersion = "14.50.35717";
            msvcDir = "${msvc-env}/msvc/VC/Tools/MSVC/${msvcVersion}";
            sdkVersion = "10.0.26100.0";
            sdkDir = "${msvc-env}/msvc/Windows Kits/10";
            sdkInclude = "${sdkDir}/include/${sdkVersion}";
            sdkLib = "${sdkDir}/lib/${sdkVersion}";
          in
          pkgs.writeText "cross.ini" ''
            [binaries]
            c = 'clang-cl'
            c_ld = 'lld-link'
            cpp = 'clang-cl'
            cpp_ld = 'lld-link'
            ar = 'llvm-ar'
            strip = 'llvm-strip'

            [properties]
            sys_root = '${msvc-env}/msvc'

            [built-in options]
            c_args = ['--target=${targetArch}-windows-msvc', '-imsvc', '${msvcDir}/atlmfc/include', '-imsvc', '${msvcDir}/include', '-imsvc', '${sdkInclude}/shared', '-imsvc', '${sdkInclude}/ucrt', '-imsvc', '${sdkInclude}/um', '-imsvc', '${sdkInclude}/winrt', '-imsvc', '${sdkInclude}/km', '/vctoolsdir', '${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion', '14.50.35717', '/winsdkdir', '${msvc-env}/msvc/Windows Kits/10', '/winsdkversion', '10.0.26100.0', '/EHs', '-gdwarf']
            cpp_args = ['--target=${targetArch}-windows-msvc', '-imsvc', '${msvcDir}/atlmfc/include', '-imsvc', '${msvcDir}/include', '-imsvc', '${sdkInclude}/shared', '-imsvc', '${sdkInclude}/ucrt', '-imsvc', '${sdkInclude}/um', '-imsvc', '${sdkInclude}/winrt', '-imsvc', '${sdkInclude}/km', '/vctoolsdir', '${msvc-env}/msvc/VC/Tools/MSVC/14.50.35717', '/vctoolsversion', '14.50.35717', '/winsdkdir', '${msvc-env}/msvc/Windows Kits/10', '/winsdkversion', '10.0.26100.0', '/EHs', '-gdwarf']
            c_link_args = ['/MACHINE:${targetMachine}', '/vctoolsdir:${msvcDir}', '/vctoolsversion:${msvcVersion}', '/winsdkdir:${sdkDir}', '/winsdkversion:${sdkVersion}', '/LIBPATH:${sdkLib}/ucrt/${targetMachine}', '/LIBPATH:${sdkLib}/um/${targetMachine}', '/LIBPATH:${msvcDir}/lib/${targetMachine}']
            cpp_link_args = ['/MACHINE:${targetMachine}', '/vctoolsdir:${msvcDir}', '/vctoolsversion:${msvcVersion}', '/winsdkdir:${sdkDir}', '/winsdkversion:${sdkVersion}', '/LIBPATH:${sdkLib}/ucrt/${targetMachine}', '/LIBPATH:${sdkLib}/um/${targetMachine}', '/LIBPATH:${msvcDir}/lib/${targetMachine}']

            [host_machine]
            system = 'windows'
            cpu_family = '${targetArch}'
            cpu = '${targetArch}'
            endian = 'little'
          '';
        inBuildEnv = msvc-env: targetArch: script:
          let
            cross-file = writeCrossFile msvc-env targetArch;
          in
          ''
            BIN=${msvc-env}/msvc/bin/x64 . ${msvc-env}/msvcenv-native.sh
            CROSS_FILE=${cross-file}
            ${script}
          '';
        mkDerivation = targetArch: config:
          let
            sanitizedConfig = removeAttrs config [ "nativeBuildInputs" "unpackPhase" "patchPhase" "configurePhase" "buildPhase" "checkPhase" "installPhase" "fixupPhase" "installCheckPhase" ];
          in
          pkgs.stdenvNoCC.mkDerivation
            ({
              nativeBuildInputs = with pkgs; [
                llvmPackages_latest.clang
                llvmPackages_latest.clang-tools
                llvmPackages_latest.lld
                llvmPackages_latest.bintools
                meson
                ninja
                msvc-env
              ] ++ (config.nativeBuildInputs or [ ]);

              unpackPhase = if (builtins.hasAttr config "unpackPhase" != null) then inBuildEnv msvc-env targetArch (config.unpackPhase) else null;
              patchPhase = if (builtins.hasAttr config "patchPhase" != null) then inBuildEnv msvc-env targetArch (config.patchPhase) else null;
              configurePhase = if (builtins.hasAttr config "configurePhase" != null) then inBuildEnv msvc-env targetArch (config.configurePhase) else null;
              buildPhase = if (builtins.hasAttr config "buildPhase" != null) then inBuildEnv msvc-env targetArch (config.buildPhase) else null;
              checkPhase = if (builtins.hasAttr config "checkPhase" != null) then inBuildEnv msvc-env targetArch (config.checkPhase) else null;
              installPhase = if (builtins.hasAttr config "installPhase" != null) then inBuildEnv msvc-env targetArch (config.installPhase) else null;
              fixupPhase = if (builtins.hasAttr config "fixupPhase" != null) then inBuildEnv msvc-env targetArch (config.fixupPhase) else null;
              installCheckPhase = if (builtins.hasAttr config "installCheckPhase" != null) then inBuildEnv msvc-env targetArch (config.installCheckPhase) else null;
            } // sanitizedConfig);
      };
    };
}

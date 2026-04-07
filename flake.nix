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
      lib =
        let
          withMsvcAttrs = targetArch: fn: fn rec {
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
            cFlags = [
              "--target=${targetArch}-windows-msvc"
              "-imsvc'${msvcDir}/atlmfc/include'"
              "-imsvc'${msvcDir}/include'"
              "-imsvc'${sdkInclude}/shared'"
              "-imsvc'${sdkInclude}/ucrt'"
              "-imsvc'${sdkInclude}/um'"
              "-imsvc'${sdkInclude}/winrt'"
              "-imsvc'${sdkInclude}/km'"
              "/vctoolsdir '${msvcDir}'"
              "/vctoolsversion '${msvcVersion}'"
              "/winsdkdir '${sdkDir}'"
              "/winsdkversion '${sdkVersion}'"
              "/EHs"
              "-gdwarf"
            ];
            ldFlags = [
              "/MACHINE:${targetMachine}"
              "/vctoolsdir:${msvcDir}"
              "/vctoolsversion:${msvcVersion}"
              "/winsdkdir:${sdkDir}"
              "/winsdkversion:${sdkVersion}"
              "/LIBPATH:${sdkLib}/ucrt/${targetMachine}"
              "/LIBPATH:${sdkLib}/um/${targetMachine}"
              "/LIBPATH:${msvcDir}/lib/${targetMachine}"
            ];
          };
        in
        rec {
          writeCrossFile = msvc-env: targetArch:
            withMsvcAttrs targetArch (
              { cFlags, ldFlags, ... }:
              pkgs.writeText "cross.ini" ''
                [binaries]
                c = 'clang-cl'
                c_ld = 'lld-link'
                cpp = 'clang-cl'
                cpp_ld = 'lld-link'
                ar = 'llvm-ar'
                strip = 'llvm-strip'
                windres = 'llvm-rc'

                [properties]
                sys_root = '${msvc-env}/msvc'

                [built-in options]
                c_args = ['${pkgs.lib.strings.join "', '" (map (pkgs.lib.replaceString "'" "") cFlags)}']
                cpp_args = ['${pkgs.lib.strings.join "', '" (map (pkgs.lib.replaceString "'" "") cFlags)}']
                c_link_args = ['/clang:-fuse-ld=lld', '${pkgs.lib.strings.join "', '" (map (pkgs.lib.replaceString "'" "") ldFlags)}']
                cpp_link_args = ['/clang:-fuse-ld=lld', '${pkgs.lib.strings.join "', '" (map (pkgs.lib.replaceString "'" "") ldFlags)}']

                [host_machine]
                system = 'windows'
                cpu_family = '${targetArch}'
                cpu = '${targetArch}'
                endian = 'little'
              ''
            );
          writeCMakeToolchain = msvc-env: targetArch:
            withMsvcAttrs targetArch (
              { cFlags, ldFlags, ... }:
              pkgs.writeText "msvc-toolchain.cmake" ''
                set(CMAKE_SYSTEM_NAME Windows)
                set(CMAKE_SYSTEM_PROCESSOR ${targetArch})

                set(CMAKE_C_COMPILER clang-cl)
                set(CMAKE_CXX_COMPILER clang-cl)
                set(CMAKE_LINKER lld-link)
                set(CMAKE_RC_COMPILER llvm-rc)

                set(CMAKE_SYSROOT "${msvc-env}/msvc")

                add_compile_options("SHELL:${pkgs.lib.strings.join "\" \"SHELL:" cFlags}")
                add_link_options("${pkgs.lib.strings.join "\" \"" ldFlags}")

                set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
              ''
            );
          inBuildEnv = msvc-env: targetArch: script:
            withMsvcAttrs targetArch (
              { cFlags, ldFlags, ... }:
              let
                cross-file = writeCrossFile msvc-env targetArch;
                cmake-toolchain = writeCMakeToolchain msvc-env targetArch;
              in
              ''
                BIN=${msvc-env}/msvc/bin/x64 . ${msvc-env}/msvcenv-native.sh
                export CROSS_FILE="${cross-file}"
                export CMAKE_TOOLCHAIN_FILE="${cmake-toolchain}"
                ${script}
              ''
            );
          mkDerivation = targetArch: config:
            let
              sanitizedConfig = removeAttrs config [ "nativeBuildInputs" "unpackPhase" "patchPhase" "configurePhase" "buildPhase" "checkPhase" "installPhase" "fixupPhase" "installCheckPhase" ];
            in
            pkgs.stdenvNoCC.mkDerivation
              ({
                nativeBuildInputs = with pkgs; [
                  llvmPackages_latest.clang-unwrapped
                  llvmPackages_latest.clang-tools
                  llvmPackages_latest.lld
                  llvmPackages_latest.bintools
                  meson
                  ninja
                  msvc-env
                ] ++ (config.nativeBuildInputs or [ ]);

                unpackPhase = if (builtins.hasAttr "unpackPhase" config) then inBuildEnv msvc-env targetArch (config.unpackPhase) else null;
                patchPhase = if (builtins.hasAttr "patchPhase" config) then inBuildEnv msvc-env targetArch (config.patchPhase) else null;
                configurePhase = if (builtins.hasAttr "configurePhase" config) then inBuildEnv msvc-env targetArch (config.configurePhase) else null;
                buildPhase = if (builtins.hasAttr "buildPhase" config) then inBuildEnv msvc-env targetArch (config.buildPhase) else null;
                checkPhase = if (builtins.hasAttr "checkPhase" config) then inBuildEnv msvc-env targetArch (config.checkPhase) else null;
                installPhase = if (builtins.hasAttr "installPhase" config) then inBuildEnv msvc-env targetArch (config.installPhase) else null;
                fixupPhase = if (builtins.hasAttr "fixupPhase" config) then inBuildEnv msvc-env targetArch (config.fixupPhase) else null;
                installCheckPhase = if (builtins.hasAttr "installCheckPhase" config) then inBuildEnv msvc-env targetArch (config.installCheckPhase) else null;
              } // sanitizedConfig);
        };
    };
}

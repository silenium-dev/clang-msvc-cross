get manifest via running from https://github.com/mstorsjo/msvc-wine:
`./vsdownload.py --save-manifest --print-version`

find latest msvc version from here (adjust Visual Studio Version in the top left if necessary):
https://learn.microsoft.com/en-us/cpp/overview/compiler-versions?view=msvc-180#visual-studio-2026-and-later

find latest windows sdk version from here:
https://learn.microsoft.com/en-us/windows/apps/windows-sdk/downloads

run build once to find versions of msvc dir (result/msvc/vc/Tools/MSVC/<version>) and
windows sdk dir (result/msvc/Windows Kits/10/Lib/<version>)
Update derivation versions and vars `msvcVersion` and `sdkVersion` in nix derivation (around line 145 in [flake.nix](flake.nix))

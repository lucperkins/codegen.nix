# Cap'n Proto plugins that aren't in Nixpkgs, pinned and built from source or
# published artifacts. codegen.nix's plugin presets use these alongside the
# plugins Nixpkgs already has (capnpc-c++, capnpc-rust, capnpc-java).
{ pkgs }:

let
  inherit (pkgs) lib;
in
{
  # Go code generation for go-capnp. `std/go.capnp`, the schema defining the
  # `$Go.package` and `$Go.import` annotations, is installed under
  # `include/` so it can be imported as "/go.capnp".
  capnpc-go = pkgs.buildGoModule rec {
    pname = "capnpc-go";
    version = "3.1.0-alpha.2";
    src = pkgs.fetchFromGitHub {
      owner = "capnproto";
      repo = "go-capnp";
      rev = "v${version}";
      hash = "sha256-BIrqiaF9rXcn6S+p/+Y6iq9g66oqH9F8qPTBOpC+Gc4=";
    };
    vendorHash = "sha256-yk2+rFNRrMH2iWnuatPyvPLvo9p1bDAihmda6i2zNV4=";
    subPackages = [ "capnpc-go" ];
    # Some of capnpc-go's golden-output tests fail at this release.
    doCheck = false;
    postInstall = ''
      mkdir -p "$out/include"
      cp std/go.capnp "$out/include/go.capnp"
    '';
    meta = {
      description = "Cap'n Proto plugin generating Go code for go-capnp";
      homepage = "https://github.com/capnproto/go-capnp";
      license = lib.licenses.mit;
      mainProgram = "capnpc-go";
    };
  };

  # TypeScript and JavaScript code generation for capnp-es. It provides
  # capnpc-ts, capnpc-js, and capnpc-dts. capnp-es has no dependencies apart
  # from its TypeScript peer dependency, which it uses to emit JavaScript.
  #
  # capnpc-js and capnpc-dts typecheck the generated code, which imports
  # "capnp-es", and TypeScript looks for it in a node_modules directory above
  # the working directory. So each wrapper runs the generator in a temporary
  # directory next to capnp-es's node_modules and copies the output back.
  capnp-es = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "capnp-es";
    version = "0.0.17";
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/capnp-es/-/capnp-es-${version}.tgz";
      hash = "sha512-uIm/Aju0TNUkL51aBbhPl/2fWsSMiqDjnTnPYyx6oCAQReGCRDl7kZPDNZFer2WhOwR9+B/72olbxUV1GgoKbw==";
    };
    installPhase = ''
      runHook preInstall
      modules="$out/lib/node_modules"
      mkdir -p "$modules/capnp-es" "$out/bin"
      cp -R . "$modules/capnp-es"
      ln -s ${pkgs.typescript_5}/lib/node_modules/typescript "$modules/typescript"
      for bin in capnpc-ts capnpc-js capnpc-dts; do
        cat > "$out/bin/$bin" <<EOF
      #!${pkgs.runtimeShell}
      set -euo pipefail
      dest="\$PWD"
      work="\$(mktemp -d)"
      trap 'rm -rf "\$work"' EXIT
      ln -s "$modules" "\$work/node_modules"
      mkdir "\$work/out"
      cp -R "\$dest/." "\$work/out/"
      cd "\$work/out"
      ${lib.getExe pkgs.nodejs} "$modules/capnp-es/dist/compiler/$bin.mjs" "\$@"
      cp -R "\$work/out/." "\$dest/"
      EOF
        chmod +x "$out/bin/$bin"
      done
      runHook postInstall
    '';
    meta = {
      description = "Cap'n Proto plugins generating TypeScript and JavaScript code for capnp-es";
      homepage = "https://github.com/unjs/capnp-es";
      license = lib.licenses.mit;
      mainProgram = "capnpc-ts";
    };
  };
}

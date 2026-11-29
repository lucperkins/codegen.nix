{
  lib,
  buildNpmPackage,
  writeShellApplication,
  python3,
}:

let
  # The static site: index.html plus hashed JS, CSS, and font assets.
  site = buildNpmPackage {
    pname = "todos-web-site";
    version = "0.1.0";
    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [
        ./package.json
        ./package-lock.json
        ./tsconfig.json
        ./index.html
        ./src
      ];
    };
    npmDepsHash = "sha256-Eb1TkqW+bbR6tvmt5l4k1kzPjTKCRwTYQrohB6aJ/vc=";
    installPhase = ''
      runHook preInstall
      cp -r dist "$out"
      runHook postInstall
    '';
  };
in
# Serves the site locally. Start a backend too, e.g. `nix run .#todos-go`.
writeShellApplication {
  name = "todos-web";
  runtimeInputs = [ python3 ];
  text = ''
    port="''${PORT:-8080}"
    echo "todos-web listening on http://127.0.0.1:$port"
    exec python3 -m http.server "$port" --bind 127.0.0.1 --directory ${site}
  '';
  derivationArgs.passthru = { inherit site; };
  meta = {
    description = "Web frontend for TodoService (connect-es)";
    mainProgram = "todos-web";
  };
}

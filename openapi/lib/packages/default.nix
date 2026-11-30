# OpenAPI tools that aren't in Nixpkgs. codegen.nix's presets use these
# alongside the tools Nixpkgs already has (openapi-generator-cli,
# oapi-codegen, openapi-python-client, vacuum, oasdiff).
{ pkgs }:

let
  inherit (pkgs) lib;
in
{
  # TypeScript types from OpenAPI specs. Its npm dependencies are pinned by
  # ./openapi-typescript/package-lock.json; to update, change the versions in
  # package.json, run `npm install --package-lock-only` there, and update
  # `npmDepsHash`.
  openapi-typescript = pkgs.buildNpmPackage {
    pname = "openapi-typescript";
    version = "7.13.0";
    src = ./openapi-typescript;
    npmDepsHash = "sha256-FgcN1sXY2UNmiGULSfCUOZb+0vg1IJExaK+5gWkO3Q0=";
    dontNpmBuild = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib" "$out/bin"
      cp -R node_modules "$out/lib/node_modules"
      ln -s "$out/lib/node_modules/openapi-typescript/bin/cli.js" "$out/bin/openapi-typescript"
      runHook postInstall
    '';
    meta = {
      description = "Generate TypeScript types from OpenAPI specs";
      homepage = "https://openapi-ts.dev";
      license = lib.licenses.mit;
      mainProgram = "openapi-typescript";
    };
  };
}

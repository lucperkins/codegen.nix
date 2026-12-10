{ lib, buildNpmPackage }:

buildNpmPackage {
  pname = "todos-typescript";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./package.json
      ./package-lock.json
      ./tsconfig.json
      ./src
    ];
  };
  npmDepsHash = "sha256-fKY+WbWGXbSOfBxDG5ErQfcoVHPoNGhgeUIdYFkzybg=";
  meta = {
    description = "Todo API client in TypeScript (openapi-fetch)";
    mainProgram = "todos-typescript";
  };
}

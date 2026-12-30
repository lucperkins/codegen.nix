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
      ./todo-client
    ];
  };
  npmDepsHash = "sha256-cROCM0CDyd4GmJin/U4tozJMz2fx/qcsUeE3UqMcVyc=";
  meta = {
    description = "Todo API client in TypeScript (smithy-typescript)";
    mainProgram = "todos-typescript";
  };
}

{ lib, buildNpmPackage }:

buildNpmPackage {
  pname = "todos-ts";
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
  npmDepsHash = "sha256-7WF/BDF1u4EH8LzCacJzYAM3CnqgWDcYVchhR+IIj0Y=";
  meta = {
    description = "Writes and reads TodoList FlatBuffers in TypeScript, on Node.js";
    mainProgram = "todos";
  };
}

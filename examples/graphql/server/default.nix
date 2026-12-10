{ lib, buildNpmPackage }:

buildNpmPackage {
  pname = "todos-server";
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
  npmDepsHash = "sha256-Rngm1xL5rZcMxQ+J75GWXqLSEttY0L8GH0wDEfK3fjg=";
  # `npm run build` (tsc) writes ./dist; the default install copies the files
  # package.json lists and links its `bin`.
  meta = {
    description = "GraphQL server for the todo schema, in TypeScript (GraphQL Yoga)";
    mainProgram = "todos-server";
  };
}

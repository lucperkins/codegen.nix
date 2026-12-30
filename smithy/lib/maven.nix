# Maven jars for Smithy: trait libraries, linters, and code generators.
#
# The Smithy CLI normally downloads the `maven` dependencies in
# smithy-build.json when it runs, which a build sandbox can't do. Instead,
# `smithy lock` resolves them ahead of time into smithy-lock.json, which holds
# the hash of every jar, and Nix fetches each one from that.
{ pkgs, lib }:

let
  parse =
    coordinates:
    let
      parts = lib.splitString ":" coordinates;
    in
    if lib.length parts != 3 then
      throw "codegen.smithy.maven: expected group:artifact:version, got ${coordinates}"
    else
      {
        group = lib.elemAt parts 0;
        artifact = lib.elemAt parts 1;
        version = lib.elemAt parts 2;
      };
in
rec {
  isLibrary = x: builtins.isAttrs x && (x._type or null) == "codegen-smithy-library";

  # The jars in a smithy-lock.json, to use in a model's or a plugin's `deps`.
  # `lockApp` writes the file.
  maven =
    { lockFile }:
    let
      lock = lib.importJSON lockFile;
    in
    {
      _type = "codegen-smithy-library";
      jars = lib.mapAttrsToList (
        coordinates:
        { sha1, ... }:
        let
          c = parse coordinates;
          path = "${
            lib.replaceStrings [ "." ] [ "/" ] c.group
          }/${c.artifact}/${c.version}/${c.artifact}-${c.version}.jar";
        in
        c
        // {
          jar = pkgs.fetchurl {
            urls = map (r: "${lib.removeSuffix "/" r}/${path}") lock.repositories;
            inherit sha1;
          };
        }
      ) lock.artifacts;
    };

  # The jars of a list of libraries. Libraries are locked separately, so when several have the same artifact, the newest one wins.
  jarsOf =
    libraries:
    let
      newest = lib.foldl' (
        acc: j:
        let
          key = "${j.group}:${j.artifact}";
        in
        if acc ? ${key} && lib.versionAtLeast acc.${key}.version j.version then
          acc
        else
          acc // { ${key} = j; }
      ) { } (lib.concatMap (l: l.jars) libraries);
    in
    map (j: "${j.jar}") (lib.attrValues newest);
}

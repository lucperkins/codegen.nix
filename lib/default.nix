# codegen.nix: schema-driven code generation tools, configured with Nix.
#
# Each tool lives in its own attribute. So far:
#
#   buf    Protobuf with buf, replacing buf.yaml, buf.gen.yaml, and buf.lock.
#   capnp  Cap'n Proto, replacing scripted `capnp compile` invocations.
{
  pkgs,
  lib ? pkgs.lib,
}:

{
  buf = import ./buf { inherit pkgs lib; };
  capnp = import ./capnp { inherit pkgs lib; };
}

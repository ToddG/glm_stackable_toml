# glm_stackable_config

This is a simple library to enable stackable toml configuration files.

[![Package Version](https://img.shields.io/hexpm/v/glm_stackable_config)](https://hex.pm/packages/glm_stackable_config)
[![Hex Docs](https://img.shields.io/badge/hex-docs-ffaff3)](https://glm-stackable-config.hexdocs.pm/)

```sh
gleam add glm_stackable_config
```
```gleam
import glm_stackable_config as gsc
import tom

pub fn main() -> Nil {
  let assert Ok(a) =
    "
    [a]
    a = 1
  "
    |> tom.parse

  let assert Ok(b) =
    "
    [b]
    b = 2
  "
    |> tom.parse

  // EXAMPLE 1 : merge two tomls
  echo a
  echo b
  echo gsc.merge(a, b)
  // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))])))])
  // dict.from_list([#("b", Table(dict.from_list([#("b", Int(2))])))])
  // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))]))), #("b", Table(dict.from_list([#("b", Int(2))])))])

  // EXAMPLE 2 : rebase one toml onto another
  let assert Ok(b2) =
    "
    [b]
    _base_ = \"a\"
    b = 2
  "
    |> tom.parse
  echo a
  echo b2
  let assert Ok(r2) = gsc.rebase(a, b2)
  echo r2
  // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))])))])
  // dict.from_list([#("b", Table(dict.from_list([#("_base_", String("a")), #("b", Int(2))])))])
  // dict.from_list([#("b", Table(dict.from_list([#("a", Int(1)), #("b", Int(2))])))])

  Nil
}

```
## Rules

This library is _simple_. Configurations are _complex_. This library intentionally does not
attempt to solve all of the complicated situations that arise when composing a graph. The
following rules/assumptions apply:

### 1. Tables are Merged
### 2. Lists are Appended

If you need different behavior, then you can either re-shape your config to match
these rules, or submit a patch that enables user defined merge behavior. For instance,
if you need lists to be overwritten, then stuff them into a table and the list field
will be overwritten. If you need a table to not be overwritten, then stuff it into
a list. Obviously, these ideas are hacks, but they seem to suffice for my needs :-).


Further documentation can be found at <https://glm-stackable-config.hexdocs.pm/>.

## Development

```sh
gleam run   # Run the project
gleam test  # Run the tests
```

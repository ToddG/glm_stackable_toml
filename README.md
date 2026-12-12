# glm_stackable_config

This is a _simple_ library to enable stackable toml configuration files. It
supports:

* merging tomls
* rebasing tomls (multiple levels deep)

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

  let assert Ok(expected) =
    "
    [a]
    a = 1

    [b]
    b = 2
    "
    |> tom.parse

  // -------------------------------------------------------
  // EXAMPLE 1 : merge two tomls
  // -------------------------------------------------------
  let r = merge(a, b)
  io.println("---------------------------------------------")
  io.println("EXAMPLE 1 : merge a and b")
  io.println("---------------------------------------------")
  a |> dict_to_json |> json.to_string |> io.println
  b |> dict_to_json |> json.to_string |> io.println
  io.println("=>")
  r |> dict_to_json |> json.to_string |> io.println
  assert r == expected

  // -------------------------------------------------------
  // EXAMPLE 2 : rebase one toml onto another
  // -------------------------------------------------------
  let assert Ok(a) =
    "
    [a]
    a = 1
  "
    |> tom.parse

  let assert Ok(b) =
    "
    [b]
    _base_ = \"a\"
    b = 2
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    a = 1
    b = 2
  "
    |> tom.parse
  io.println("---------------------------------------------")
  io.println("EXAMPLE 2 : rebase a <- b")
  io.println("---------------------------------------------")
  a |> dict_to_json |> json.to_string |> io.println
  b |> dict_to_json |> json.to_string |> io.println
  let assert Ok(r) = rebase(a, b)
  io.println("=>")
  r |> dict_to_json |> json.to_string |> io.println
  assert r == expected

  // -------------------------------------------------------
  // EXAMPLE 3 : multi-level rebase
  // -------------------------------------------------------
  let assert Ok(a) =
    "
    [a]
    a = 1
  "
    |> tom.parse
  let assert Ok(b) =
    "
    [b]
    _base_ = \"a\"
    b = 2
  "
    |> tom.parse
  let assert Ok(c) =
    "
    [c]
    _base_ = \"b\"
    c = 3
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [a]
    a = 1

    [b]
    a = 1
    b = 2

    [c]
    a = 1
    b = 2
    c = 3
  "
    |> tom.parse
  io.println("---------------------------------------------")
  io.println("EXAMPLE 3 : merge, then recursive rebase,")
  io.println("            where a <- b <- c")
  io.println("---------------------------------------------")
  a |> dict_to_json |> json.to_string |> io.println
  b |> dict_to_json |> json.to_string |> io.println
  c |> dict_to_json |> json.to_string |> io.println
  let assert Ok(m) = list.reduce([a, b, c], merge)
  m |> dict_to_json |> json.to_string |> io.println
  let assert Ok(r) = rebase(m, m)
  io.println("=>")
  r |> dict_to_json |> json.to_string |> io.println
  assert r == expected

  Nil
}
```

Outputs:

```bash
---------------------------------------------
EXAMPLE 1 : merge a and b
---------------------------------------------
{"a":{"a":1}}
{"b":{"b":2}}
=>
{"a":{"a":1},"b":{"b":2}}
---------------------------------------------
EXAMPLE 2 : rebase a <- b
---------------------------------------------
{"a":{"a":1}}
{"b":{"_base_":"a","b":2}}
=>
{"b":{"a":1,"b":2}}
---------------------------------------------
EXAMPLE 3 : merge, then recursive rebase,
            where a <- b <- c
---------------------------------------------
{"a":{"a":1}}
{"b":{"_base_":"a","b":2}}
{"c":{"_base_":"b","c":3}}
{"a":{"a":1},"b":{"_base_":"a","b":2},"c":{"_base_":"b","c":3}}
=>
{"a":{"a":1},"b":{"a":1,"b":2},"c":{"a":1,"b":2,"c":3}}
```

## Rules

This library is _simple_. However, real-world configurations are _complex_.
This library intentionally does not attempt to solve all of the situations that
arise when composing a graph. The following rules/assumptions apply:

### 1. Tables are Merged
### 2. Lists are Appended

If you need different behavior, then you can either re-shape your config to
match these rules, or submit a patch that enables user defined merge behavior.
For instance, if you need lists to be overwritten, then stuff the list into a
table. Lists are not overwritten. If you need a table to not be overwritten,
then stuff it into a list. Obviously, these ideas are hacks, but they seem to
suffice for my needs :-).

See the tests for more details.

Further documentation can be found at
<https://glm-stackable-config.hexdocs.pm/>.

## Development

```sh
make all
```

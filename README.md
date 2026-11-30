# glm_stackable_config

[![Package Version](https://img.shields.io/hexpm/v/glm_stackable_config)](https://hex.pm/packages/glm_stackable_config)
[![Hex Docs](https://img.shields.io/badge/hex-docs-ffaff3)](https://glm-stackable-config.hexdocs.pm/)

```sh
gleam add glm_stackable_config
```
```gleam
import glm_stackable_config as gsc
import tom

pub fn main() -> Nil {
  use final_toml <- result.try({
    "config1.toml"
    |> tom.parse
    |> gsc.merge(tom.parse("config2.toml"))
    |> gsc.merge(tom.parse("config3.toml"))
  })
  // now either transform the toml into a gleam record, or use
  // it directly via tom.get_{int|float|string|bool}() functions.
}
```

Further documentation can be found at <https://glm-stackable-config.hexdocs.pm/>.

## Development

```sh
gleam run   # Run the project
gleam test  # Run the tests
```

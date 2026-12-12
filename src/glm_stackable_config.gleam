import gleam/dict.{type Dict}
import gleam/list
import gleam/result
import gleam/string
import logging
import tom.{type Toml, Array, ArrayOfTables, InlineTable, String, Table}

pub const const_base_path = "_base_"

pub type StackableError {
  UnableToRebaseFoundWrongType(String, Toml)
  UnableToRebaseTableFoundWrongType(String, List(String), Toml)
  UnableToRebaseTableNothingFound(String, List(String))
  UnableToRebaseNothingFound(String, Dict(String, Toml))
  UnableToRebaseNothingFoundForTempKey(String, Nil)
  UnableToRebaseMaxCountExceeded(Int, Int)
}

/// merge old and new dictionaries with the following custom rules:
///
/// * Tables are merged
/// * Arrays are appended
///
pub fn merge(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Dict(String, Toml) {
  dict.combine(old, new, merge_tomls)
}

fn merge_tomls(old: Toml, new: Toml) -> Toml {
  case old, new {
    // merge tables
    Table(old_dict), Table(new_dict) | InlineTable(old_dict), Table(new_dict) -> {
      Table(merge(old_dict, new_dict))
    }
    // merge inline tables
    InlineTable(old_dict), InlineTable(new_dict)
    | Table(old_dict), InlineTable(new_dict)
    -> {
      InlineTable(merge(old_dict, new_dict))
    }
    // append array of tables
    ArrayOfTables(old_tables), ArrayOfTables(new_tables) -> {
      ArrayOfTables(list.append(old_tables, new_tables))
    }
    // append arrays
    Array(old_array), Array(new_array) -> {
      Array(list.append(old_array, new_array))
    }
    // new values supercede old values for all other value types
    _, new_toml -> new_toml
  }
}

/// Walk the graph to a depth of 'max' and rebase items.
pub fn recursive_rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  count: Int,
  max: Int,
) -> Result(Dict(String, Toml), StackableError) {
  case count < max {
    False -> Error(UnableToRebaseMaxCountExceeded(count, max))
    True -> {
      // do rebase
      use rebased <- result.try(rebase(old, new))
      // check for changes
      case rebased == new {
        True -> {
          // no changes, return
          rebased |> Ok
        }
        False -> {
          // last rebase found things to do, so try again
          recursive_rebase(rebased, rebased, count + 1, max)
        }
      }
    }
  }
}

/// Walk the 'new' graph and search for any tables with a key="_base_"
/// with a String value. If found, then the 'old' graph is searched
/// for a matching Table. If one is found, then the 'new' table is
/// merged onto the 'old' table, creating a new 'rebased' table.
///
pub fn rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Result(Dict(String, Toml), StackableError) {
  // merge in a base if one is specified and it exists
  let new = case new |> dict.has_key(const_base_path) {
    True -> {
      case new |> dict.get(const_base_path) {
        Ok(String(base_toml_path)) -> {
          old
          |> tom.get(base_toml_path |> string.split("."))
          |> result.map(fn(base_toml) {
            case base_toml {
              Table(base_table) | InlineTable(base_table) -> {
                let merged = merge(base_table, new)
                let filtered_merged =
                  merged
                  |> dict.filter(fn(k, v) {
                    !{
                      k == const_base_path && v == base_toml_path |> tom.String
                    }
                  })
                filtered_merged
              }
              _ -> {
                logging.log(
                  logging.Warning,
                  "rebase failed: can only merge Table and InlineTable",
                )
                new
              }
            }
            // 
          })
          |> result.unwrap(new)
        }
        Error(_) -> {
          logging.log(
            logging.Warning,
            "rebase failed: const_base_path not found, even though dict has key",
          )
          new
        }
        _ -> {
          logging.log(
            logging.Warning,
            "rebase failed: const_base_path found, but has wrong type",
          )
          new
        }
      }
    }
    False -> {
      // this is not an error.
      // this toml has no base path reference, continue processing...
      new
    }
  }

  // recurse the rest of the fields of the new dict
  new
  |> dict.map_values(fn(_k, v) { do_rebase(old, v) |> result.unwrap(v) })
  |> Ok
}

fn do_rebase(old: Dict(String, Toml), v: Toml) -> Result(Toml, StackableError) {
  case v {
    Array(tomls) -> {
      tomls
      |> list.map(fn(toml) { do_rebase(old, toml) })
      |> result.all
      |> result.map(fn(rebased_tomls) { rebased_tomls |> Array })
    }
    ArrayOfTables(tables) -> {
      tables
      |> list.map(fn(table) { rebase(old, table) })
      |> result.all
      |> result.map(fn(rebased_tables) { rebased_tables |> ArrayOfTables })
    }
    Table(table) -> {
      table |> rebase(old, _) |> result.map(fn(rebased) { rebased |> Table })
    }
    InlineTable(table) -> {
      table
      |> rebase(old, _)
      |> result.map(fn(rebased) { rebased |> InlineTable })
    }
    _ -> v |> Ok
  }
}
// pub fn main() -> Nil {
//   let assert Ok(a) =
//     "
//     [a]
//     a = 1
//   "
//     |> tom.parse

//   let assert Ok(b) =
//     "
//     [b]
//     b = 2
//   "
//     |> tom.parse

//   // EXAMPLE 1 : merge two tomls
//   echo a
//   echo b
//   echo merge(a, b)
//   // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))])))])
//   // dict.from_list([#("b", Table(dict.from_list([#("b", Int(2))])))])
//   // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))]))), #("b", Table(dict.from_list([#("b", Int(2))])))])

//   // EXAMPLE 2 : rebase one toml onto another
//   let assert Ok(b2) =
//     "
//     [b]
//     _base_ = \"a\"
//     b = 2
//   "
//     |> tom.parse
//   echo a
//   echo b2
//   let assert Ok(r2) = rebase(a, b2)
//   echo r2
//   // dict.from_list([#("a", Table(dict.from_list([#("a", Int(1))])))])
//   // dict.from_list([#("b", Table(dict.from_list([#("_base_", String("a")), #("b", Int(2))])))])
//   // dict.from_list([#("b", Table(dict.from_list([#("a", Int(1)), #("b", Int(2))])))])

//   Nil
// }

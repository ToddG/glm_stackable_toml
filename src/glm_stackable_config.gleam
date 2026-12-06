import gleam/dict.{type Dict}
import gleam/list
import gleam/result
import tom.{type Toml, Array, ArrayOfTables, InlineTable, String, Table}

pub const const_base_path = "_base_"

pub type StackableError {
  UnableToRebaseFoundWrongType(String, Toml)
  UnableToRebaseTableFoundWrongType(String, List(String), Toml)
  UnableToRebaseTableNothingFound(String, List(String))
  UnableToRebaseNothingFound(String, Dict(String, Toml))
  UnableToRebaseNothingFoundForTempKey(String, Nil)
}

/// merge old and new dictionaries with the following custom rules:
///
/// Tables are merged recursively.
/// Arrays are appended, including ArrayOfTables.
///
pub fn merge(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Dict(String, Toml) {
  dict.combine(old, new, merge_dicts)
}

fn merge_dicts(old: Toml, new: Toml) -> Toml {
  case old, new {
    Table(old_dict), Table(new_dict) -> {
      Table(merge(old_dict, new_dict))
    }
    InlineTable(old_dict), InlineTable(new_dict) -> {
      Table(merge(old_dict, new_dict))
    }
    ArrayOfTables(old_tables), ArrayOfTables(new_tables) -> {
      ArrayOfTables(list.append(old_tables, new_tables))
    }
    Array(old_array), Array(new_array) -> {
      Array(list.append(old_array, new_array))
    }
    _, new_toml -> new_toml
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
  do_rebase(old, new)
}

fn do_rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Result(Dict(String, Toml), StackableError) {
  use rebased <- result.try(case dict.has_key(new, const_base_path) {
    False -> {
      new |> Ok
    }
    True -> {
      case dict.get(new, const_base_path) {
        Error(_) -> Error(UnableToRebaseNothingFound(const_base_path, new))
        Ok(String(base_path)) -> {
          case rebase_table(old, new, base_path) {
            Ok(rebased) -> rebased |> Ok
            Error(e) -> Error(e)
          }
        }
        Ok(wrong_type) ->
          Error(UnableToRebaseFoundWrongType(const_base_path, wrong_type))
      }
    }
  })
  dict.keys(rebased)
  |> list.map(fn(k) {
    case k, dict.get(rebased, k) {
      _, Ok(ArrayOfTables(tables)) -> {
        tables
        |> list.map(fn(t) { do_rebase(old, t) })
        |> result.all
        |> result.map(fn(rtables) { #(k, rtables |> tom.ArrayOfTables) })
      }
      _, Ok(Table(table)) | _, Ok(InlineTable(table)) -> {
        table
        |> do_rebase(old, _)
        |> result.map(fn(rtable) { #(k, rtable |> tom.Table) })
      }
      _, Ok(Array(items)) -> {
        let temp_key = k <> "_rebase"
        items
        |> list.map(fn(item) {
          // push toml into a dict
          do_rebase(old, [#(temp_key, item)] |> dict.from_list)
          |> result.try(fn(rebased) {
            // extract toml from dict
            rebased
            |> dict.get(temp_key)
            |> result.map_error(UnableToRebaseNothingFoundForTempKey(
              temp_key,
              _,
            ))
          })
        })
        |> result.all
        |> result.map(fn(ritems) { #(k, ritems |> tom.Array) })
      }
      _, Ok(toml) -> {
        #(k, toml) |> Ok
      }
      _, Error(_) -> Error(UnableToRebaseNothingFound(k, rebased))
    }
  })
  |> result.all
  |> result.map(fn(r) { r |> dict.from_list })
}

fn rebase_table(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  old_path: String,
) -> Result(Dict(String, Toml), StackableError) {
  case dict.get(old, old_path) {
    Ok(Table(base_table)) -> {
      merge(base_table, new) |> remove_processed_path(old_path) |> Ok
    }
    Ok(wrong_type) ->
      Error(UnableToRebaseTableFoundWrongType(
        old_path,
        dict.keys(old),
        wrong_type,
      ))
    Error(_) -> Error(UnableToRebaseTableNothingFound(old_path, dict.keys(old)))
  }
}

fn remove_processed_path(
  dict: Dict(String, Toml),
  old_path: String,
) -> Dict(String, Toml) {
  let old_path_toml = old_path |> tom.String
  dict
  |> dict.filter(fn(k, v) { !{ k == const_base_path && v == old_path_toml } })
}

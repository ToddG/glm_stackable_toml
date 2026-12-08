import gleam/dict.{type Dict}
import gleam/list
import gleam/result
import gleam/set
import gleam/string
import tom.{type Toml, Array, ArrayOfTables, InlineTable, String, Table}

// key, value points to a toml
pub const const_base_path = "_base_"

// key, value is csv of merge options
pub const const_merge_config = "_merge_config_"

pub type StackableError {
  UnableToRebaseFoundWrongType(String, Toml)
  UnableToRebaseTableFoundWrongType(String, List(String), Toml)
  UnableToRebaseTableNothingFound(String, List(String))
  UnableToRebaseNothingFound(String, Dict(String, Toml))
  UnableToRebaseNothingFoundForTempKey(String, Nil)
}

pub type TableMergeOption {
  TableReplace
  TableMerge
}

pub type InlineTableMergeOption {
  InlineTableReplace
  InlineTableMerge
}

pub type ArrayOfTablesMergeOption {
  ArrayOfTablesReplace
  ArrayOfTablesAppend
}

pub type ArrayMergeOption {
  ArrayReplace
  ArrayAppend
}

pub type MergeConfig {
  MergeConfig(
    table: TableMergeOption,
    inline_table: InlineTableMergeOption,
    array_of_tables: ArrayOfTablesMergeOption,
    array: ArrayMergeOption,
  )
}

pub const default_merge_config = MergeConfig(
  table: TableMerge,
  inline_table: InlineTableMerge,
  array_of_tables: ArrayOfTablesAppend,
  array: ArrayAppend,
)

/// merge old and new dictionaries following the rules in the merge_config.
pub fn merge(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Dict(String, Toml) {
  do_merge(old, new, default_merge_config)
}

pub fn do_merge(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  merge_config: MergeConfig,
) -> Dict(String, Toml) {
  dict.combine(old, new, fn(old: Toml, new: Toml) {
    merge_dicts(old, new, merge_config)
  })
}

fn merge_dicts(old: Toml, new: Toml, merge_config: MergeConfig) -> Toml {
  case old, new {
    Table(old_dict), Table(new_dict) -> {
      case merge_config.table {
        TableReplace -> Table(new_dict)
        TableMerge -> {
          case load_new_merge_config(new_dict) {
            Ok(new_merge_config) ->
              Table(do_merge(old_dict, new_dict, new_merge_config))
            _ -> Table(do_merge(old_dict, new_dict, merge_config))
          }
        }
      }
    }
    InlineTable(old_dict), InlineTable(new_dict) -> {
      case merge_config.inline_table {
        InlineTableReplace -> Table(new_dict)
        InlineTableMerge -> {
          case load_new_merge_config(new_dict) {
            Ok(new_merge_config) ->
              Table(do_merge(old_dict, new_dict, new_merge_config))
            _ -> Table(do_merge(old_dict, new_dict, merge_config))
          }
        }
      }
    }
    ArrayOfTables(old_tables), ArrayOfTables(new_tables) -> {
      case merge_config.array_of_tables {
        ArrayOfTablesReplace -> ArrayOfTables(new_tables)
        ArrayOfTablesAppend ->
          ArrayOfTables(list.append(old_tables, new_tables))
      }
    }
    Array(old_array), Array(new_array) -> {
      case merge_config.array {
        ArrayReplace -> Array(new_array)
        ArrayAppend -> Array(list.append(old_array, new_array))
      }
    }
    _, new_toml -> new_toml
  }
}

fn load_new_merge_config(
  new_dict: Dict(String, Toml),
) -> Result(MergeConfig, Nil) {
  new_dict
  |> dict.get(const_merge_config)
  |> result.map_error(fn(_) { Nil })
  |> result.try(fn(v) {
    case v {
      String(new_config_str) -> {
        let values = new_config_str |> string.split(",") |> set.from_list

        let table = case values |> set.contains("tablereplace") {
          True -> TableReplace
          _ -> TableMerge
        }
        let inline_table = case values |> set.contains("inlinetablereplace") {
          True -> InlineTableReplace
          _ -> InlineTableMerge
        }

        let array_of_tables = case
          values |> set.contains("arrayoftablesreplace")
        {
          True -> ArrayOfTablesReplace
          _ -> ArrayOfTablesAppend
        }

        let array = case values |> set.contains("arrayreplace") {
          True -> ArrayReplace
          _ -> ArrayAppend
        }

        MergeConfig(table:, inline_table:, array_of_tables:, array:) |> Ok
      }
      _ -> Error(Nil)
    }
  })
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
  do_rebase(old, new, default_merge_config)
}

pub fn do_rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  merge_config: MergeConfig,
) -> Result(Dict(String, Toml), StackableError) {
  use current_merge_config <- result.try(case load_new_merge_config(new) {
    Ok(new_merge_config) -> new_merge_config |> Ok
    _ -> merge_config |> Ok
  })
  use rebased <- result.try(case dict.has_key(new, const_base_path) {
    False -> {
      new |> Ok
    }
    True -> {
      case dict.get(new, const_base_path) {
        Error(_) -> Error(UnableToRebaseNothingFound(const_base_path, new))
        Ok(String(base_path)) -> {
          case rebase_table(old, new, base_path, current_merge_config) {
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
        |> list.map(fn(t) { do_rebase(old, t, current_merge_config) })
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
  merge_config: MergeConfig,
) -> Result(Dict(String, Toml), StackableError) {
  case dict.get(old, old_path) {
    Ok(Table(base_table)) -> {
      do_merge(base_table, new, merge_config)
      |> remove_processed_path(old_path)
      |> Ok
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

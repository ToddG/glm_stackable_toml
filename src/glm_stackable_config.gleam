import gleam/dict.{type Dict}
import gleam/io
import gleam/json
import gleam/list
import gleam/result
import gleam/set.{type Set}
import gleam/string
import gleam/time/calendar
import gleam/time/duration
import gleam/time/timestamp
import tom.{type Toml, Array, ArrayOfTables, InlineTable, String, Table}

pub const const_base_path = "_base_"

pub type StackableError {
  UnableToRebaseMaxCountExceeded(Int, Int)
  UnableToRebaseWithBaseCircularReference(String, Set(String))
  UnableToRebaseWithBaseCannotMergeNonTable
  UnableToRebaseWithBaseBaseNotFound(String)
  UnableToRebaseInvalidBaseReference
}

pub fn dict_to_json(d: Dict(String, Toml)) -> json.Json {
  d
  |> dict.map_values(fn(_k, v) { toml_to_json(v) })
  |> dict.to_list
  |> json.object
}

pub fn toml_to_json(t: tom.Toml) -> json.Json {
  case t {
    tom.Int(v) -> json.int(v)
    tom.Float(v) -> json.float(v)
    tom.Infinity(sign) -> {
      case sign {
        tom.Positive -> "+inf" |> json.string
        tom.Negative -> "-inf" |> json.string
      }
    }
    tom.Nan(sign) -> {
      case sign {
        tom.Positive -> "+nan" |> json.string
        tom.Negative -> "-nan" |> json.string
      }
    }
    tom.Bool(v) -> json.bool(v)
    String(v) -> json.string(v)
    tom.Date(date) -> {
      let #(seconds, nanoseconds) =
        timestamp.from_calendar(
          date:,
          time: calendar.TimeOfDay(0, 0, 0, 0),
          offset: calendar.utc_offset,
        )
        |> timestamp.to_unix_seconds_and_nanoseconds
      json.object([
        #("seconds", seconds |> json.int),
        #("nanoseconds", nanoseconds |> json.int),
      ])
    }
    tom.Time(t) -> {
      json.object([
        #("hours", t.hours |> json.int),
        #("minutes", t.minutes |> json.int),
        #("seconds", t.seconds |> json.int),
        #("nanoseconds", t.nanoseconds |> json.int),
      ])
    }
    tom.DateTime(date:, time:, offset:) -> {
      let #(seconds, nanoseconds) =
        timestamp.from_calendar(date:, time:, offset: case offset {
          tom.Local -> duration.seconds(0)
          tom.Offset(duration) -> duration
        })
        |> timestamp.to_unix_seconds_and_nanoseconds
      json.object([
        #("seconds", seconds |> json.int),
        #("nanoseconds", nanoseconds |> json.int),
      ])
    }
    Array(v) -> v |> json.array(toml_to_json)
    ArrayOfTables(v) -> v |> json.array(dict_to_json)
    Table(v) -> v |> dict_to_json
    InlineTable(v) -> v |> dict_to_json
  }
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
    Table(old_dict), Table(new_dict) | InlineTable(old_dict), Table(new_dict) ->
      Table(merge(old_dict, new_dict))
    // merge inline tables
    InlineTable(old_dict), InlineTable(new_dict)
    | Table(old_dict), InlineTable(new_dict)
    -> InlineTable(merge(old_dict, new_dict))
    // append array of tables
    ArrayOfTables(old_tables), ArrayOfTables(new_tables) ->
      ArrayOfTables(list.append(old_tables, new_tables))
    // append arrays
    Array(old_array), Array(new_array) ->
      Array(list.append(old_array, new_array))
    // new values supersede old values for all other value types
    _, new_toml -> new_toml
  }
}

pub const default_max_rebase_count = 10

/// Rebase `new` onto `old`, iterating to a fixpoint (bounded by
/// `default_max_rebase_count` passes).
pub fn rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
) -> Result(Dict(String, Toml), StackableError) {
  recursive_rebase(old, new, 0, default_max_rebase_count)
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
      // One pass over the graph, starting a fresh resolution chain.
      // `seen` is local to a single pass: bases resolved in earlier
      // passes are not on the current chain.
      use rebased <- result.try(do_rebase(old, new, set.new()))
      case rebased == new {
        True -> Ok(rebased)
        False -> recursive_rebase(rebased, rebased, count + 1, max)
      }
    }
  }
}

/// One rebase pass over `new`.
///
/// `seen` is the chain of `_base_` paths currently being resolved.
/// A path appearing twice in one chain means the base hierarchy
/// depends on itself: reported as
/// `UnableToRebaseWithBaseCircularReference` instead of recursing
/// forever. `seen` is never shared between sibling tables, so
/// several tables may legitimately base themselves on the same
/// path.
fn do_rebase(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  seen: Set(String),
) -> Result(Dict(String, Toml), StackableError) {
  case dict.get(new, const_base_path) {
    Ok(String(base_toml_path)) -> {
      use rebased <- result.try(rebase_with_base(old, new, base_toml_path, seen))
      // Children of the merged table are NOT part of this table's
      // base chain: recurse with the original `seen`, so a child
      // may base itself on the same path as its parent did.
      recurse_fields(old, rebased, seen)
    }
    Ok(_) -> Error(UnableToRebaseInvalidBaseReference)
    Error(Nil) ->
      // Not an error, no base path reference, continue processing normally.
      recurse_fields(old, new, seen)
  }
}

/// Rebase `new` onto the table found in `old` at `base_toml_path`.
fn rebase_with_base(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  base_toml_path: String,
  seen: Set(String),
) -> Result(Dict(String, Toml), StackableError) {
  case set.contains(seen, base_toml_path) {
    True -> Error(UnableToRebaseWithBaseCircularReference(base_toml_path, seen))
    False -> {
      // Record the path BEFORE descending into the base table, so
      // that a base chain looping back onto itself is detected here
      // on the second visit instead of recursing forever.
      let seen = set.insert(seen, base_toml_path)
      case tom.get(old, string.split(base_toml_path, ".")) {
        Ok(Table(base_table)) | Ok(InlineTable(base_table)) -> {
          // Recursively rebase the base table itself before merging;
          // it inherits this table's chain, extended with this path.
          use rebased_base <- result.try(do_rebase(old, base_table, seen))

          // Drop the resolved base reference from the merged result.
          merge(rebased_base, new)
          |> dict.filter(fn(k, v) {
            !{ k == const_base_path && v == String(base_toml_path) }
          })
          |> Ok
        }
        Ok(_) -> Error(UnableToRebaseWithBaseCannotMergeNonTable)
        Error(_) -> Error(UnableToRebaseWithBaseBaseNotFound(base_toml_path))
      }
    }
  }
}

/// Recurse into every field of `new`, rebasing each value; the first
/// failing field aborts the whole traversal. Every field receives the
/// same `seen` that its enclosing table did.
fn recurse_fields(
  old: Dict(String, Toml),
  new: Dict(String, Toml),
  seen: Set(String),
) -> Result(Dict(String, Toml), StackableError) {
  new
  |> dict.to_list
  |> list.try_map(fn(r) {
    let #(k, v) = r
    do_rebase_toml(old, v, seen) |> result.map(fn(t) { #(k, t) })
  })
  |> result.map(dict.from_list)
}

/// Rebase one `Toml` value, recursing into arrays and tables.
fn do_rebase_toml(
  old: Dict(String, Toml),
  v: Toml,
  seen: Set(String),
) -> Result(Toml, StackableError) {
  case v {
    Array(tomls) ->
      tomls
      |> list.try_map(do_rebase_toml(old, _, seen))
      |> result.map(fn(rebased) { Array(rebased) })
    ArrayOfTables(tables) ->
      tables
      |> list.try_map(do_rebase(old, _, seen))
      |> result.map(fn(rebased) { ArrayOfTables(rebased) })
    Table(table) ->
      do_rebase(old, table, seen)
      |> result.map(fn(rebased) { Table(rebased) })
    InlineTable(table) ->
      do_rebase(old, table, seen)
      |> result.map(fn(rebased) { InlineTable(rebased) })
    _ -> Ok(v)
  }
}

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

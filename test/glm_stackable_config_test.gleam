import gleam/dict
import gleam/list
import gleam/result
import gleam/set
import gleeunit
import glm_stackable_config as gsc
import tom.{type Toml, Array, Int, Table}

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn recursive_rebase_01_test() {
  let assert Ok(base) =
    "
    [a]
    [a.b]
    [a.b.c]
    x = 0
    y = 0
    z = 0

    [b]
    [b.c]
    [b.c.d]
    _base_ = \"a.b.c\"
    y = 88
  "
    |> tom.parse

  let assert Ok(t1) =
    "
    [q]
    [q.r]
    [q.r.s]
    _base_ = \"b.c.d\"
    x = 99
  "
    |> tom.parse

  let assert Ok(expected) =
    "
    [q.r.s]
    x = 99
    y = 88
    z = 0
  "
    |> tom.parse

  let assert Ok(rebased_base) = gsc.rebase(base, base)
  assert gsc.rebase(rebased_base, t1) == Ok(expected)
}

pub fn cycle_should_fail_test() {
  let assert Ok(base) =
    "
    [a]
    _base_ = \"b\"
    a = 1

    [b]
    _base_ = \"a\"
    b = 2
  "
    |> tom.parse
  let assert Error(gsc.UnableToRebaseWithBaseCircularReference(_, _)) =
    gsc.rebase(base, base)
}

pub fn self_cycle_should_fail_test() {
  let assert Ok(base) =
    "
    [a]
    _base_ = \"a\"
    a = 1
  "
    |> tom.parse

  let assert Error(gsc.UnableToRebaseWithBaseCircularReference("a", seen)) =
    gsc.rebase(base, base)
  assert seen == set.from_list(["a"])
}

pub fn shared_base_test() {
  let assert Ok(base) =
    "
    [common]
    a0 = 0

    [c]
    _base_ = \"common\"

    [d]
    _base_ = \"common\"
    d0 = 1
  "
    |> tom.parse

  let assert Ok(expected) =
    "
    [common]
    a0 = 0

    [c]
    a0 = 0

    [d]
    a0 = 0
    d0 = 1
  "
    |> tom.parse
  assert gsc.rebase(base, base) == Ok(expected)
}

pub fn int_test() {
  let lhs = dict.from_list([#("a", tom.Int(1))])
  let rhs = dict.from_list([#("a", tom.Int(2))])
  let expected = dict.from_list([#("a", tom.Int(2))])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn string_test() {
  let lhs = dict.from_list([#("a", tom.String("1"))])
  let rhs = dict.from_list([#("a", tom.String("2"))])
  let expected = dict.from_list([#("a", tom.String("2"))])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn bool_test() {
  let lhs = dict.from_list([#("a", tom.Bool(True))])
  let rhs = dict.from_list([#("a", tom.Bool(False))])
  let expected = dict.from_list([#("a", tom.Bool(False))])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn array_test() {
  let lhs = dict.from_list([#("a", tom.Array([tom.Int(1), tom.Int(2)]))])
  let rhs = dict.from_list([#("a", tom.Array([tom.Int(3), tom.Int(4)]))])
  let expected =
    dict.from_list([
      #("a", tom.Array([tom.Int(1), tom.Int(2), tom.Int(3), tom.Int(4)])),
    ])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn merge_table_test() {
  let assert Ok(lhs) =
    "
    [a]
    a = 1
    b = {
      c0 = 0,
      c1 = 1
    }
  "
    |> tom.parse
  let assert Ok(rhs) =
    "
    [a]
    a2 = 2
    b = {
      c2 = 2
    }
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [a]
    a = 1
    a2 = 2
    b = {
      c0 = 0,
      c1 = 1,
      c2 = 2
    }
  "
    |> tom.parse
  assert gsc.merge(lhs, rhs) == expected
}

pub fn merge_array_of_tables_test() {
  let assert Ok(lhs) =
    "
    [a]
    a = [
      {
        b = 1,
        c = {
          d = 0,
        },
      }
    ]
  "
    |> tom.parse
  let assert Ok(rhs) =
    "
    [a]
    a = [
      {
        e = 1,
        f = {
          g = 0,
        },
      }
    ]
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [a]
    a = [
      {
        b = 1,
        c = {
          d = 0,
        },
      },
      {
        e = 1,
        f = {
          g = 0,
        },
      }
    ]
  "
    |> tom.parse

  assert gsc.merge(lhs, rhs) == expected
}

pub fn no_rebase_test() {
  let assert Ok(base) =
    "
    [a]
    a = {
      a0 = 0,
      a1 = 1,
    }
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    b = {
      b0 = 0,
      b1 = {
        c0 = 0,
        c1 = 1
      }
    }
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(t1)
}

pub fn rebase_01_test() {
  let assert Ok(base) =
    "
    [common]
    a0 = 0
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    _base_ = \"common\"
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    a0 = 0
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn rebase_02_test() {
  let assert Ok(base) =
    "
    [wibble]
    wobble = {
      a0 = 0
    }
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    _base_ = \"wibble.wobble\"
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    a0 = 0
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn rebase_03_test() {
  let assert Ok(base) =
    "
    [wibble]
    z = 1
    wobble = {
      a0 = 0
    }
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    q = 1
    c = {
      _base_ = \"wibble.wobble\",
      a0 = 1,
      a1 = 1
    }
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    q = 1
    c = {
      a0 = 1,
      a1 = 1
    }
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn rebase_04_test() {
  let assert Ok(base) =
    "
    [wibble]
    wobble = {
      a0 = [1,2,3]
    }
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    c = {
      _base_ = \"wibble.wobble\",
      a0 = [3,4,5]
    }
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    c = {
      a0 = [1,2,3,3,4,5]
    }
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn rebase_05_test() {
  let assert Ok(base) =
    "
    [wibble]
    wobble = {
      a0 = {
        x = 0,
        y = 0
      }
    }
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [b]
    c = {
      _base_ = \"wibble.wobble\",
      a0 = {
        x = 99
      }
    }
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [b]
    c = {
      a0 = {
        x = 99,
        y = 0
      }
    }
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn rebase_06_test() {
  let assert Ok(base) =
    "
    [a]
    [a.b]
    [a.b.c]
    x = 0
    y = 0
  "
    |> tom.parse
  let assert Ok(t1) =
    "
    [q]
    [q.r]
    [q.r.s]
    _base_ = \"a.b.c\"
    x = 99
  "
    |> tom.parse
  let assert Ok(expected) =
    "
    [q.r.s]
    x = 99
    y = 0
  "
    |> tom.parse
  assert gsc.rebase(base, t1) == Ok(expected)
}

pub fn reduce_test() {
  let a1 =
    dict.from_list([
      #(
        "a1",
        tom.Table(
          dict.from_list([
            #("b1", tom.Int(1)),
          ]),
        ),
      ),
    ])
  let a2 =
    dict.from_list([
      #(
        "a2",
        tom.Table(
          dict.from_list([
            #("_base_", tom.String("a1")),
            #("b2", tom.Int(1)),
          ]),
        ),
      ),
    ])
  let a3 =
    dict.from_list([
      #(
        "a3",
        tom.Table(
          dict.from_list([
            #("_base_", tom.String("a2")),
            #("b3", tom.Int(1)),
          ]),
        ),
      ),
    ])

  assert {
      [a1, a2, a3]
      |> list.reduce(fn(acc, x) {
        gsc.merge(acc, x)
        |> gsc.rebase(acc, _)
        |> result.unwrap(dict.from_list([]))
      })
    }
    == [
      #(
        "a1",
        tom.Table(
          dict.from_list([
            #("b1", tom.Int(1)),
          ]),
        ),
      ),
      #(
        "a2",
        tom.Table(
          dict.from_list([
            #("b1", tom.Int(1)),
            #("b2", tom.Int(1)),
          ]),
        ),
      ),
      #(
        "a3",
        tom.Table(
          dict.from_list([
            #("b1", tom.Int(1)),
            #("b2", tom.Int(1)),
            #("b3", tom.Int(1)),
          ]),
        ),
      ),
    ]
    |> dict.from_list()
    |> Ok
}

/// test nesting a table in an Array
pub fn nested_array_test() {
  let a1 =
    dict.from_list([
      #(
        "a1",
        tom.Table(
          dict.from_list([
            #("b1", tom.Int(1)),
          ]),
        ),
      ),
    ])

  // ---------------------------------------------------
  // 'base' is created from a1, a2, a3... and is
  // subsequently used in merging and rebasing
  // 'new', below...
  // ---------------------------------------------------
  let assert Ok(base) =
    // [a1, a2, a3]
    [a1]
    |> list.reduce(fn(acc, x) {
      gsc.merge(acc, x)
      |> gsc.rebase(acc, _)
      |> result.unwrap(dict.from_list([]))
    })

  let c1 =
    dict.from_list([
      #(
        "c1",
        tom.Table(
          dict.from_list([
            #("_base_", tom.String("a1")),
            #("d1", tom.Int(1)),
          ]),
        ),
      ),
    ])
    |> tom.Table

  // ---------------------------------------------------
  // 'new'
  // ---------------------------------------------------
  // let new = dict.from_list([#("a", tom.Array([c1, c2, c3]))])
  let new = dict.from_list([#("a", tom.Array([c1]))])

  // ---------------------------------------------------
  // this is the meat of this test:
  // merge and rebase 'base' and 'new'... especially checking
  // behaviour when the dicts are nested inside an Array
  // ---------------------------------------------------
  assert [base, new]
    |> list.reduce(fn(acc, x) {
      gsc.merge(acc, x)
      |> gsc.rebase(acc, _)
      |> result.unwrap(dict.from_list([]))
    })
    == Ok(
      [
        #(
          "a",
          Array([
            Table(
              dict.from_list([
                #(
                  "c1",
                  Table(
                    dict.from_list([
                      #("b1", Int(1)),
                      #("d1", Int(1)),
                    ]),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        #("a1", Table(dict.from_list([#("b1", Int(1))]))),
      ]
      |> dict.from_list,
    )
}

// ---------------------------------------------------------------------------
// A chain a -> b -> c where every level contributes to the same array.
// Each ancestor's elements must appear exactly ONCE in the derived table,
// and re-running rebase over already-resolved output must not grow arrays
// ---------------------------------------------------------------------------
pub fn chained_base_arrays_concatenated_exactly_once_test() {
  let assert Ok(base) =
    "
    [a]
    resources = [1, 2]

    [b]
    _base_ = \"a\"
    resources = [3]

    [c]
    _base_ = \"b\"
    resources = [4]
  "
    |> tom.parse

  let assert Ok(expected) =
    "
    [a]
    resources = [1, 2]

    [b]
    resources = [1, 2, 3]

    [c]
    resources = [1, 2, 3, 4]
  "
    |> tom.parse

  let assert Ok(rebased) = gsc.rebase(base, base)
  assert rebased == expected

  // assert that a second pass is now a strict no-op.
  let assert Ok(rebased_again) = gsc.rebase(rebased, rebased)
  assert rebased_again == expected
}

// ---------------------------------------------------------------------------
// Same guarantee for arrays of tables, since merge_tomls also concatenates
// ArrayOfTables with list.append.
// ---------------------------------------------------------------------------
pub fn chained_base_array_of_tables_concatenated_exactly_once_test() {
  let assert Ok(base) =
    "
    [pool]
    workers = [{ name = \"w1\" }]

    [team]
    _base_ = \"pool\"
    workers = [{ name = \"w2\" }]

    [org]
    _base_ = \"team\"
    workers = [{ name = \"w3\" }]
  "
    |> tom.parse

  let assert Ok(expected) =
    "
    [pool]
    workers = [{ name = \"w1\" }]

    [team]
    workers = [{ name = \"w1\" }, { name = \"w2\" }]

    [org]
    workers = [{ name = \"w1\" }, { name = \"w2\" }, { name = \"w3\" }]
  "
    |> tom.parse

  let assert Ok(rebased) = gsc.rebase(base, base)
  assert rebased == expected

  let assert Ok(rebased_again) = gsc.rebase(rebased, rebased)
  assert rebased_again == expected
}

// ---------------------------------------------------------------------------
// Diamond inheritance: two siblings derive from the same base. Each sibling
// must inherit the base's array exactly once, and the shared base itself
// must stay untouched.
// ---------------------------------------------------------------------------
pub fn diamond_shared_base_arrays_inherited_once_test() {
  let assert Ok(base) =
    "
    [common]
    items = [0]

    [left]
    _base_ = \"common\"
    items = [1]

    [right]
    _base_ = \"common\"
    items = [2]
  "
    |> tom.parse

  let assert Ok(expected) =
    "
    [common]
    items = [0]

    [left]
    items = [0, 1]

    [right]
    items = [0, 2]
  "
    |> tom.parse

  let assert Ok(rebased) = gsc.rebase(base, base)
  assert rebased == expected
}

// ---------------------------------------------------------------------------
// Deep chain (4 levels) resolved transitively in one pass, plus the global
// invariant that a fully rebased document contains no _base_ references
// anywhere (top level, nested tables, arrays, or arrays of tables).
// ---------------------------------------------------------------------------
pub fn deep_chain_resolves_and_leaves_no_base_references_test() {
  let assert Ok(base) =
    "
    [l1]
    v1 = 1
    items = [1]

    [l2]
    _base_ = \"l1\"
    v2 = 2
    items = [2]

    [l3]
    _base_ = \"l2\"
    v3 = 3
    items = [3]

    [l4]
    _base_ = \"l3\"
    v4 = 4
    items = [4]
  "
    |> tom.parse

  let assert Ok(rebased) = gsc.rebase(base, base)

  // The deepest level sees the full chain, each element exactly once.
  let assert Ok(expected) =
    "
    [l4]
    v1 = 1
    v2 = 2
    v3 = 3
    v4 = 4
    items = [1, 2, 3, 4]
  "
    |> tom.parse

  let assert Ok(Table(l4)) = dict.get(rebased, "l4")
  let assert Ok(Table(expected_l4)) = dict.get(expected, "l4")
  assert l4 == expected_l4

  // No _base_ key survives anywhere in the resolved document.
  assert !contains_base_reference(Table(rebased))
}

fn contains_base_reference(toml_value: Toml) -> Bool {
  case toml_value {
    tom.Table(fields) | tom.InlineTable(fields) ->
      dict.has_key(fields, gsc.const_base_path)
      || list.any(dict.values(fields), contains_base_reference)
    tom.Array(items) -> list.any(items, contains_base_reference)
    tom.ArrayOfTables(tables) ->
      list.any(tables, fn(table) { contains_base_reference(Table(table)) })
    _ -> False
  }
}

// ---------------------------------------------------------------------------
// The README / glm_freebsd_cloud workflow: stack several layers with
// list.reduce(..., merge), then rebase. Mirrors the existing reduce_test
// but additionally asserts idempotence of an explicit second rebase over
// already-resolved output.
// ---------------------------------------------------------------------------
pub fn reduce_then_rebase_is_stable_test() {
  let assert Ok(a1) =
    "
    [a1]
    b1 = 1
    items = [1]
  "
    |> tom.parse

  let assert Ok(a2) =
    "
    [a2]
    _base_ = \"a1\"
    b2 = 2
    items = [2]
  "
    |> tom.parse

  let assert Ok(a3) =
    "
    [a3]
    _base_ = \"a2\"
    b3 = 3
    items = [3]
  "
    |> tom.parse

  let assert Ok(m) = list.reduce([a1, a2, a3], gsc.merge)

  let assert Ok(rebased) = gsc.rebase(m, m)

  // Re-rebasing resolved output must be a no-op.
  let assert Ok(rebased_again) = gsc.rebase(rebased, rebased)
  assert rebased_again == rebased

  // And the accumulated array was built exactly once along the chain.
  let assert Ok(Table(a3_table)) = dict.get(rebased, "a3")
  let assert Ok(Array(items)) = dict.get(a3_table, "items")
  assert items == [Int(1), Int(2), Int(3)]

  let assert Ok(Table(a3_table_again)) = dict.get(rebased_again, "a3")
  let assert Ok(Array(items_again)) = dict.get(a3_table_again, "items")
  assert items_again == [Int(1), Int(2), Int(3)]
}

import gleam/dict
import gleam/list
import gleam/result
import gleam/set
import gleeunit
import glm_stackable_config as gsc
import tom.{Array, Int, Table}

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

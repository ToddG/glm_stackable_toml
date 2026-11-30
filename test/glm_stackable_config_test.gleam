import gleam/dict
import gleeunit
import glm_stackable_config as gsc
import tom

pub fn main() -> Nil {
  gleeunit.main()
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

pub fn table_test() {
  let lhs =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ),
      ),
    ])
  let rhs =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("a2", tom.Int(2)),
            #("b", tom.Table(dict.from_list([#("c2", tom.Int(2))]))),
          ]),
        ),
      ),
    ])
  let expected =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("a", tom.Int(1)),
            #("a2", tom.Int(2)),
            #(
              "b",
              tom.Table(
                dict.from_list([
                  #("c0", tom.Int(0)),
                  #("c1", tom.Int(1)),
                  #("c2", tom.Int(2)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn array_of_tables_test() {
  let lhs =
    dict.from_list([
      #(
        "a",
        tom.ArrayOfTables([
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ]),
      ),
    ])

  let rhs =
    dict.from_list([
      #(
        "a",
        tom.ArrayOfTables([
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ]),
      ),
    ])

  let expected =
    dict.from_list([
      #(
        "a",
        tom.ArrayOfTables([
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ]),
      ),
    ])
  assert gsc.merge(lhs, rhs) == expected
}

pub fn no_rebase_test() {
  let base =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("a1", tom.Int(1)),
            #("a2", tom.Int(2)),
            #("a3", tom.Int(3)),
            #("a4", tom.Int(4)),
            #("b", tom.Int(5)),
          ]),
        ),
      ),
    ])
  let t1 =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("a", tom.Int(1)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ),
      ),
    ])

  assert gsc.rebase(base, t1) == Ok(t1)
}

pub fn rebase_test() {
  let base =
    dict.from_list([
      #(
        "wibble",
        tom.Table(
          dict.from_list([
            #("a1", tom.Int(1)),
            #("a2", tom.Int(2)),
            #("a3", tom.Int(3)),
            #("a4", tom.Int(4)),
            #("b", tom.Int(5)),
          ]),
        ),
      ),
    ])
  let t1 =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            #("_base_", tom.String("wibble")),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ),
      ),
    ])

  let expected =
    dict.from_list([
      #(
        "a",
        tom.Table(
          dict.from_list([
            // "a" is the path to the base table in the 'old' dict
            #("_base_", tom.String("wibble")),
            #("a1", tom.Int(1)),
            #("a2", tom.Int(2)),
            #("a3", tom.Int(3)),
            #("a4", tom.Int(4)),
            #(
              "b",
              tom.Table(
                dict.from_list([#("c0", tom.Int(0)), #("c1", tom.Int(1))]),
              ),
            ),
          ]),
        ),
      ),
    ])

  assert gsc.rebase(base, t1) == Ok(expected)
}

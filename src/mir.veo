import std.math;
import std.mem;
import std.sys;
import std;
import types;
import basic;
import lexer;
import ast;

pub const VAL_INT   = 0;
pub const VAL_FLOAT = 1;
pub const VAL_STR   = 2;
pub const VAL_NIL   = 3;

pub struct Value {
    pub kind: i32;
    pub as_int: u64;
    pub as_float: f64;
    pub as_str: std.StringView;
}

impl Value {
    pub static func from_int(as_int: u64): Value {
        return Value { kind: VAL_INT, as_int: as_int, as_float: 0.0, as_str: std.StringView.from("") };
    }

    pub static func from_float(as_float: f64): Value {
        return Value { kind: VAL_FLOAT, as_int: 0, as_float: as_float, as_str: std.StringView.from("") };
    }

    pub static func from_string(as_str: std.StringView): Value {
        return Value { kind: VAL_STR, as_int: 0, as_float: 0.0, as_str: as_str };
    }

    pub static func from_nil(): Value {
        return Value { kind: VAL_NIL, as_int: 0, as_float: 0.0, as_str: std.StringView.from("") };
    }
}

pub const OP_DEF_ID   = 0;
pub const OP_LOCAL_ID = 1;
pub const OP_CONST    = 2;

pub struct Operand {
    pub kind: i32;
    pub def_id: basic.DefId;
    pub local_id: u32;
    pub val: Value;
}

impl Operand {
    pub static func from_def_id(id: basic.DefId): Operand {
        return Operand { kind: OP_DEF_ID, def_id: id };
    }

    pub static func from_local_id(id: u32): Operand {
        return Operand { kind: OP_LOCAL_ID, local_id: id };
    }

    pub static func from_const(val: Value): Operand {
        return Operand { kind: OP_CONST, val: val };
    }
}

pub const INST_BIN   = 0;
pub const INST_UN    = 1;
pub const INST_LOAD  = 2;
pub const INST_STORE = 3;

pub struct Inst {
    pub kind: i32;
    pub op_kind: i32;
    pub op1: Operand;
    pub op2: Operand;
}

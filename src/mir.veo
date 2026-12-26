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

pub struct GlobalVariable {
    pub name: std.String;
    pub ty: *types.Type;
    pub init: Value;
}

impl GlobalVariable {
    pub static func new(name: std.String, ty: *types.Type, init: Value): GlobalVariable {
        return GlobalVariable { name: name, ty: ty, init: init };
    }

    pub func set_name(new_name: std.String) {
        let last_name = this.name;

        this.name = new_name;

        last_name.destroy();
    }

    pub func set_initializer(new_value: Value) {
        this.init = new_value;
    }
}

pub struct OptionGlobalVariable {
    has_val: bool;
    val: GlobalVariable;
}

impl OptionGlobalVariable {
    pub static func some(val: GlobalVariable): OptionGlobalVariable {
        return OptionGlobalVariable { has_val: true, val: val };
    }

    pub static func none(): OptionGlobalVariable {
        return OptionGlobalVariable { has_val: false };
    }

    pub func has_val(): bool {
        return this.has_val;
    }

    pub func unwrap(): GlobalVariable {
        if !this.has_val {
            std.panic("Called unwrap() on a 'None' value (Option is empty)");
        }
        return this.val;
    }

    pub func unwrap_or(err_val: GlobalVariable): GlobalVariable {
        if !this.has_val {
            return err_val;
        }
        return this.val;
    }
}

// HashMaps

const MAP_STATE_EMPTY     = 0;
const MAP_STATE_OCCUPIED  = 1;
const MAP_STATE_TOMBSTONE = 2;

func hash_string(key: std.StringView): u32 {
    let hash = 2166136261u32;
    for let i = 0uz, i < key.len(), i += 1 {
        hash ^= *(key.data() + i);
        hash *= 16777619u32;
    }
    return hash;
}

struct HashMapDefIdGlobalVarEntry {
    pub key: basic.DefId;
    pub val: GlobalVariable;
    pub state: i32;
}

pub struct HashMapDefIdGlobalVar {
    pub buckets: *HashMapDefIdGlobalVarEntry;
    len: usize;
    cap: usize;
    tompstones_count: usize;
}

impl HashMapDefIdGlobalVar {
    pub static func new(): HashMapDefIdGlobalVar {
        let cap = 8uz;
        let buckets = sys.malloc(cap * @size_of(HashMapDefIdGlobalVarEntry))
            .(*HashMapDefIdGlobalVarEntry);
        for let i = 0uz, i < cap, i += 1 {
            (buckets + i).state = MAP_STATE_EMPTY;
        }
        return HashMapDefIdGlobalVar { buckets: buckets, len: 0uz, cap: cap, tompstones_count: 0uz };
    }

    func resize(new_cap: usize) {
        let old_buckets = this.buckets;
        let old_cap = this.cap;

        let buckets = sys.malloc(new_cap * @size_of(HashMapDefIdGlobalVarEntry))
            .(*HashMapDefIdGlobalVarEntry);
        for let i = 0uz, i < new_cap, i += 1 {
            (buckets + i).state = MAP_STATE_EMPTY;
        }
        this.cap = new_cap;
        this.tompstones_count = 0;

        let mask = new_cap - 1uz;
        for let i = 0uz, i < old_cap, i += 1 {
            if (old_buckets + i).state != MAP_STATE_OCCUPIED {
                continue;
            }

            let key = (old_buckets + i).key;
            let hash = hash_string(std.StringView.from((&key).(*u8), @size_of(key)));
            let index = hash.(usize) & mask;
            for (buckets + index).state != MAP_STATE_EMPTY {
                index = (index + 1uz) & mask;
            }
            (buckets + index).key = key;
            (buckets + index).val = (old_buckets + i).val;
            (buckets + index).state = MAP_STATE_OCCUPIED;
        }
        this.buckets = buckets;
        sys.free(old_buckets.(*u8));
    }

    pub func insert(key: basic.DefId, val: GlobalVariable): bool {
        if (this.len + this.tompstones_count) * 10uz >= this.cap * 7uz {
            // resize
            if this.tompstones_count > this.len {
                this.resize(this.cap);
            } else {
                this.resize(this.cap * 2uz);
            }
        }

        let hash = hash_string(std.StringView.from((&key).(*u8), @size_of(key)));
        let mask = this.cap - 1uz;
        let index = hash.(usize) & mask;
        let first_tompstone_idx = (-1).(usize);

        for {
            let entry = this.buckets + index;

            if entry.state == MAP_STATE_EMPTY {
                if first_tompstone_idx != (-1).(usize) {
                    index = first_tompstone_idx;
                    entry = this.buckets + index;
                    this.tompstones_count -= 1;
                }
                entry.key = key;
                entry.val = val;
                entry.state = MAP_STATE_OCCUPIED;
                this.len += 1;
                return true;
            }

            if entry.state == MAP_STATE_OCCUPIED {
                if entry.key.equals(key) {
                    entry.val = val;
                    return false;
                }
            } else if entry.state == MAP_STATE_TOMBSTONE {
                if first_tompstone_idx == (-1).(usize) {
                    first_tompstone_idx = index;
                }
            }

            index = (index + 1uz) & mask;
        }
    }

    pub func get(key: basic.DefId): OptionGlobalVariable {
        let hash = hash_string(std.StringView.from((&key).(*u8), @size_of(key)));
        let mask = this.cap - 1uz;
        let index = hash.(usize) & mask;

        for {
            let entry = this.buckets + index;
            if entry.state == MAP_STATE_EMPTY {
                return OptionGlobalVariable.none();
            }

            if entry.state == MAP_STATE_OCCUPIED && entry.key.equals(key) {
                return OptionGlobalVariable.some(entry.val);
            }

            index = (index + 1uz) & mask;
        }

        return OptionGlobalVariable.none();
    }

    pub func len(): usize {
        return this.len;
    }

    pub func cap(): usize {
        return this.cap;
    }

    pub func destroy() {
        sys.free(this.buckets.(*u8));
        this.buckets = nil;
        this.len = 0;
        this.cap = 0;
        this.tompstones_count = 0;
    }
}

pub struct Context {
    pub global_vars: HashMapDefIdGlobalVar;
}

impl Context {
    pub static func new(): Context {
        return Context { global_vars: HashMapDefIdGlobalVar.new() };
    }

    pub func insert_global_variable(def_id: basic.DefId, gv: GlobalVariable): bool {
        return this.global_vars.insert(def_id, gv);
    }

    pub func get_gv(def_id: basic.DefId): OptionGlobalVariable {
        return this.global_vars.get(def_id);
    }

    pub func set_gv_initializer(def_id: basic.DefId, v: Value): bool {
        let gv = this.global_vars.get(def_id);
        if !gv.has_val() {
            return false;
        }

        let new_gv = gv.unwrap();
        new_gv.set_initializer(v);
        return this.global_vars.insert(def_id, new_gv);
    }
}

pub struct Builder {
    ctx: *Context;
}

impl Builder {
    pub static func new(ctx: *Context): Builder {
        return Builder { ctx: ctx };
    }

    pub func create_global_var(
        def_id: basic.DefId, name: std.String, ty: *types.Type, init: Value
    ): OptionGlobalVariable {
        let gv = GlobalVariable.new(name, ty, init);
        if this.ctx.insert_global_variable(def_id, gv) {
            return OptionGlobalVariable.some(gv);
        }
        return OptionGlobalVariable.none();
    }

    pub func set_gv_initializer(def_id: basic.DefId, v: Value): bool {
        return this.ctx.set_gv_initializer(def_id, v);
    }

    pub func create_int(v: u64): Value {
        return Value.from_int(v);
    }
}

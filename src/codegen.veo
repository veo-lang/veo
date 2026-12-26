import std.math;
import std.mem;
import std.sys;
import std;
import types;
import basic;
import mir;
import llvm.bindings;
import lexer;
import ast;

pub struct CodeGen {
    ctx: bindings.LLVMContextRef;
    m: bindings.LLVMModuleRef;
}

impl CodeGen {
    pub static func new(): CodeGen {
        let ctx = bindings.LLVMContextCreate();
        return CodeGen {
            ctx: ctx,
            m: bindings.LLVMModuleCreateWithNameInContext("mod", ctx)
        };
    }

    pub func generate(mir: *mir.Context) {

    }
}

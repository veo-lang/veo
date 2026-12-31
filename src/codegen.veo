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

    pub func dump_mod(file_name: *u8, err: **u8) {
        bindings.LLVMPrintModuleToFile(this.m, file_name, err);
    }

    pub func generate(mir: *mir.Context) {
        this.generate_global_variables(mir);
    }

    pub func module(): bindings.LLVMModuleRef {
        return this.m;
    }

    func generate_global_variables(mir: *mir.Context) {
        let buckets = mir.global_vars.buckets;
        let count = mir.global_vars.len();
        for let i = 0uz, i < count, i += 1 {
            let gv = (buckets + i).val;
            if gv.name.empty() || gv.ty == nil {
                continue;
            }
            this.generate_gv(gv);
        }
    }

    func generate_gv(gv: mir.GlobalVariable) {
        let ty = this.get_llvm_ty(gv.ty);
        let llvm_gv = bindings.LLVMAddGlobal(this.m, ty, gv.name.data());
    }

    func get_llvm_ty(ty: *types.Type): bindings.LLVMTypeRef {
        let kind = ty.kind();
        if kind == types.TYPE_INT {
            let bits = ty.(*types.IntType).width;
            return bindings.LLVMIntTypeInContext(this.ctx, bits);
        }

        // fallback
        return bindings.LLVMInt32TypeInContext(this.ctx);
    }
}

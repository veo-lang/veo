import std.math;
import std;
import basic;
import lexer;
import std.fs;
import std.mem;
import std.io;
import std.sys;
import types;
import ast;
import mir;
import sema;
import llvm.bindings;
import codegen;
import diag;

let emit_ir  = true;
let emit_asm = true;

func main(): i32 {
    let main_file_name = std.StringView.from("src/tests/test.veo");
    let obj_file_name = std.StringView.from("src/tests/test.o");
    let asm_file_name = std.StringView.from("src/tests/test.s");
    let bin_file_name = std.StringView.from("src/tests/test");
    let llvm_file_name = std.StringView.from("src/tests/test.ll");
    let main_file = fs.File.open(main_file_name, "r");
    if !main_file.is_open() {
        std.panic("Cannot open file src/main.veo");
    }
    let content   = main_file.read_all();
    let mgr       = basic.SourceMgr.new();
    let engine    = diag.DiagEngine.new(&mgr);
    let buffer_id = mgr.add_buffer(main_file_name, content); // [OWNERSHIP: ACQUIRE]
    let mod_id    = basic.hash64("main", 4uz);

    let lex       = lexer.Lexer.new(&engine, mgr, buffer_id);
    let ty_ctx    = types.Context.new();
    let ast_ctx   = ast.Context.new();
    let parser    = ast.Parser.new(&lex, &engine, &ty_ctx, &ast_ctx);
    let parse_res = parser.parse();

    let dumper: ast.Dumper;
    dumper.dump(parse_res);

    let sema_ctx = sema.Context.new(&ty_ctx);

    let resolver = sema.NamesResolver.new(&engine, &sema_ctx);
    resolver.resolve(parse_res);
    sema_ctx.dump_resolutions();

    if engine.has_errs() {
        engine.render();
        return 1;
    }

    let type_checker = sema.TypeChecker.new(&engine, &sema_ctx);
    type_checker.check(parse_res);
    if engine.has_errs() {
        engine.render();
        return 1;
    }

    let mir_ctx     = mir.Context.new();
    let mir_builder = mir.Builder.new(&mir_ctx);
    let mir_lowerer = sema.MIRLowerer.new(&mir_builder, &sema_ctx);
    mir_lowerer.lower(parse_res);

    let gen = codegen.CodeGen.new();
    gen.generate(&mir_ctx);

    /*
    let mod_printing_err: *u8;
    gen.dump_mod(llvm_file_name.data(), &mod_printing_err);
    if mod_printing_err != nil {
        io.print("printing module to file error: ");
        io.println(mod_printing_err);
        return 1;
    }
    */

    engine.render();

    bindings.init_llvm();

    let target: bindings.LLVMTargetRef;
    let target_err: *u8;
    let triple_str = "x86_64-pc-linux-gnu";

    if bindings.LLVMGetTargetFromTriple(triple_str, &target, &target_err) {
        io.print("\033[31mError looking up target: \033[0m");
        io.println(target_err);
        bindings.LLVMDisposeMessage(target_err);
        mgr.destroy();
        return 1;
    }

    let cpu            = "generic";
    let features       = "";
    let opt_level      = bindings.LLVMCodeGenOptLevel.none();
    let reloc          = bindings.LLVMRelocMode.pic();
    let code_model     = bindings.LLVMCodeModel.default();
    let target_machine = bindings.LLVMCreateTargetMachine(
        target, triple_str, cpu, features, opt_level, reloc, code_model
    );
    let data_layout    = bindings.LLVMCreateTargetDataLayout(target_machine);

    let module = gen.module();

    let print_mod_err_msg: *u8;
    if emit_ir && bindings.LLVMPrintModuleToFile(module, llvm_file_name.data(), &print_mod_err_msg) {
        io.print("\033[31mError on prints LLVM IR to file: \033[0m");
        io.println(print_mod_err_msg);
        bindings.LLVMDisposeMessage(print_mod_err_msg);
        mgr.destroy();
        return 1;
    }

    if !emit_obj_file(module, target_machine, obj_file_name.data()) {
        bindings.LLVMDisposeTargetData(data_layout);
        bindings.LLVMDisposeTargetMachine(target_machine);
        mgr.destroy();
        return 1;
    }

    if emit_asm && !emit_asm_file(module, target_machine, asm_file_name.data()) {
        bindings.LLVMDisposeTargetData(data_layout);
        bindings.LLVMDisposeTargetMachine(target_machine);
        mgr.destroy();
        return 1;
    }

    let cmd = std.String.from("clang \"");
    cmd.append(obj_file_name);
    cmd.append("\" -o \"");
    cmd.append(bin_file_name);
    cmd.append("\"");
    sys.system(cmd.data());
    cmd.destroy();

    bindings.LLVMDisposeTargetData(data_layout);
    bindings.LLVMDisposeTargetMachine(target_machine);

    engine.destroy();
    mgr.destroy();
    return 0;
}

func emit_file(
    module: bindings.LLVMModuleRef,
    target_machine: bindings.LLVMTargetMachineRef,
    file_name: *u8,
    file_type: bindings.LLVMCodeGenFileType): bool {
    let error_msg: *u8;
    if bindings.LLVMTargetMachineEmitToFile(target_machine, module, file_name, file_type, &error_msg) {
        io.print("\033[31mCould not emit file ");
        io.print(file_name);
        io.print(": ");
        io.print(error_msg);
        io.println("\033[0m");
        bindings.LLVMDisposeMessage(error_msg);
        return false;
    }
    return true;
}

func emit_obj_file(
    module: bindings.LLVMModuleRef,
    target_machine: bindings.LLVMTargetMachineRef,
    file_name: *u8): bool {
    return emit_file(module, target_machine, file_name, bindings.LLVMCodeGenFileType.object_file());
}

func emit_asm_file(
    module: bindings.LLVMModuleRef,
    target_machine: bindings.LLVMTargetMachineRef,
    file_name: *u8): bool {
    return emit_file(module, target_machine, file_name, bindings.LLVMCodeGenFileType.assembly());
}

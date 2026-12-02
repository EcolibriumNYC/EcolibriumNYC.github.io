// Export what a learner needs from one program: its functions (with
// decompiled C and disassembly) and its strings (with the functions that
// use them). Writes <out>.json, and <out>.html from viewer.html with the
// data built in, so the page opens without a server.
// Run by analyzeHeadless with: -postScript ExportJson.java <out>
//@category Export

import java.io.File;
import java.nio.file.Files;
import java.util.*;

import com.google.gson.GsonBuilder;

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.*;
import ghidra.program.model.symbol.Reference;
import ghidra.program.util.DefinedStringIterator;

public class ExportJson extends GhidraScript {
  @Override
  protected void run() throws Exception {
    String out = getScriptArgs().length > 0 ? getScriptArgs()[0] : "ghidra";

    DecompInterface decomp = new DecompInterface();
    decomp.openProgram(currentProgram);

    List<Map<String, Object>> functions = new ArrayList<>();
    for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
      if (f.isExternal() || f.isThunk()) continue;  // skip library stubs
      Map<String, Object> fn = new LinkedHashMap<>();
      fn.put("name", f.getName());
      fn.put("address", f.getEntryPoint().toString());
      DecompileResults r = decomp.decompileFunction(f, 30, monitor);
      fn.put("c", r.decompileCompleted() ? r.getDecompiledFunction().getC() : "");
      List<String> asm = new ArrayList<>();
      for (Instruction i : currentProgram.getListing().getInstructions(f.getBody(), true)) {
        asm.add(i.getAddress() + "  " + i);
      }
      fn.put("asm", asm);
      functions.add(fn);
    }

    List<Map<String, Object>> strings = new ArrayList<>();
    for (Data d : DefinedStringIterator.forProgram(currentProgram)) {
      Set<String> usedBy = new TreeSet<>();
      for (Reference ref : getReferencesTo(d.getAddress())) {
        Function f = getFunctionContaining(ref.getFromAddress());
        if (f != null) usedBy.add(f.getName());
      }
      Map<String, Object> s = new LinkedHashMap<>();
      s.put("address", d.getAddress().toString());
      s.put("value", String.valueOf(d.getValue()));
      s.put("usedBy", usedBy);
      strings.add(s);
    }

    Map<String, Object> doc = new LinkedHashMap<>();
    doc.put("program", currentProgram.getName());
    doc.put("language", currentProgram.getLanguageID().toString());
    doc.put("functions", functions);
    doc.put("strings", strings);
    String json = new GsonBuilder().setPrettyPrinting().disableHtmlEscaping().create().toJson(doc);
    Files.writeString(new File(out + ".json").toPath(), json);

    File viewer = new File(getSourceFile().getParentFile().getFile(false), "viewer.html");
    String html = Files.readString(viewer.toPath())
        .replace("/*DATA*/null", json.replace("</", "<\\/"));  // keep </script> out of the data
    Files.writeString(new File(out + ".html").toPath(), html);
    println("wrote " + out + ".json and " + out + ".html");
  }
}

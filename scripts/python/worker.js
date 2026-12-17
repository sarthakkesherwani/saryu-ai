// Each invocation gets a brand-new MicroPython VM, in-memory files and isolated globals.
self.onmessage = async ({data}) => {
  const bytes = new Uint8Array(49152)
  let written = 0
  const output = char => {
    if (written >= bytes.length) throw Error('Output limit reached.')
    bytes[written++] = char[0]
  }
  let result = ''
  try {
    const source = atob(wasmBase64)
    const wasm = new Uint8Array(source.length)
    for (let i=0; i<source.length; i++) wasm[i]=source.charCodeAt(i)
    const binary = await WebAssembly.compile(wasm)
    let offset = 0
    const raw = String(data.stdin || '').replace(/\r\n?/g,'\n')
    const input = new TextEncoder().encode(raw + (raw && !raw.endsWith('\n') ? '\n':''))
    const mp = await loadMicroPython({
      binary, heapsize:4194304, pystack:4096,
      stdin:()=>offset<input.length?input[offset++]:null,
      stdout:output, stderr:output, linebuffer:false
    })
    mp.globals.set('_saryu_input', raw)
    mp.runPython(`
def _readline(prompt="", _lines=iter(_saryu_input.splitlines())):
    if prompt:
        print(prompt, end="")
    try:
        return next(_lines)
    except StopIteration:
        raise EOFError("Add a line of input for each input() call.")
input = _readline
del _saryu_input, _readline
`)
    mp.runPython(data.code)
  } catch (e) {
    result = written >= bytes.length ? 'Output limit reached (48 KB).' :
      String(e?.message || e || 'Python failed.').slice(0,3000)
  }
  const printed = new TextDecoder().decode(bytes.subarray(0, written))
  postMessage(printed + (printed && result && !printed.endsWith('\n')?'\n':'') + result)
}

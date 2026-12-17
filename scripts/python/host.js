// Saryu Python uses MicroPython WebAssembly (see licenses/MicroPython.txt).
// Runs only when requested, in a disposable worker with no native bridge.
(() => {
  let current = null
  window.stopPython = () => { if (current) current('Stopped.') }
  window.runPython = (code, stdin = '') => {
    window.stopPython()
    return new Promise(resolve => {
      let worker, url, timer
      const done = text => {
        if (current !== done) return
        current = null
        clearTimeout(timer)
        if (worker) worker.terminate()
        if (url) URL.revokeObjectURL(url)
        resolve(text)
      }
      current = done
      try {
        if (!String(code).trim()) return done('Write some Python code first.')
        if (code.length>100000 || stdin.length>65536) return done('Try a shorter program or less input.')
        url = URL.createObjectURL(new Blob([workerSource],{type:'text/javascript'}))
        worker = new Worker(url)
        worker.onmessage = ({data}) => {
          if (typeof data==='string') done(data.slice(0,53000) || 'Finished with no output.')
        }
        worker.onerror = error => {
          error.preventDefault()
          done(error.message || 'Could not start Python. Try opening the app again.')
        }
        timer = setTimeout(()=>done('Stopped after 5 seconds. Check your loops and input.'),5000)
        worker.postMessage({code:String(code),stdin:String(stdin)})
      } catch (e) { done(String(e.message || e)) }
    })
  }
  const workerSource = __BUNDLE__
})()

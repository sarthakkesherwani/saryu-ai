'use strict'
const {contextBridge, ipcRenderer} = require('electron')
contextBridge.exposeInMainWorld('saryuHost', {
  postMessage(message) { ipcRenderer.send('saryu:message', message) },
  onMessage(callback) { ipcRenderer.on('saryu:event', (_, kind, value) => callback(kind, value)) },
  pythonResult(id, result) { ipcRenderer.send('saryu:python', id, result) }
})

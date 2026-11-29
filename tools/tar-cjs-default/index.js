'use strict'
// @capacitor/cli 6 compiles `import tar from 'tar'` to
//   tslib.__importDefault(require('tar')).default.extract(...)
// node-tar 7 (the only line with fixes for the 2025-2026 path-traversal advisories) ships a
// CommonJS build marked __esModule with named exports and no `default`, so Capacitor's call
// crashed ("Cannot read properties of undefined (reading 'extract')").
// This shim re-exports patched node-tar 7 unchanged and adds `default` pointing at the same
// module. The only API Capacitor CLI 6 uses is extract({ file, cwd }), identical in tar 6 and 7.
const tar = require('tar7')
module.exports = Object.assign({}, tar, { default: tar, __esModule: true })

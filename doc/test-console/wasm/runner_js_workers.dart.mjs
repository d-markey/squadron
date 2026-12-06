// Compiles a dart2wasm-generated main module from `source` which can then
// be instantiated via the `instantiate` method.
//
// `source` needs to be a `Response` object (or promise thereof) e.g. created
// via the `fetch()` JS API.
export async function compileStreaming(source) {
  const builtins = {builtins: ['js-string']};
  return new CompiledApp(
      await WebAssembly.compileStreaming(source, builtins), builtins);
}

// Compiles a dart2wasm-generated wasm module from `bytes` which is then
// instantiable via the `instantiate` method.
export async function compile(bytes) {
  const builtins = {builtins: ['js-string']};
  return new CompiledApp(await WebAssembly.compile(bytes, builtins), builtins);
}

class CompiledApp {
  constructor(module, builtins) {
    this.module = module;
    this.builtins = builtins;
  }

  // The second argument is an options object containing:
  // `loadDeferredModules` is a JS function that takes an array of module names
  //   matching wasm files produced by the dart2wasm compiler. It also takes a
  //   callback that should be invoked for each loaded module with 2 arguments:
  //   (1) the module name, (2) the loaded module in a format supported by
  //   `WebAssembly.compile` or `WebAssembly.compileStreaming`. The callback
  //   returns a Promise that resolves when the module is instantiated.
  //   loadDeferredModules should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  // `loadDeferredId` is a JS function that takes load ID produced by the
  //   compiler when the `use-load-ids` option is passed. Each load ID maps to
  //   one or more wasm files as specified in the emitted JSON file. It also
  //   takes a callback that should be invoked for each loaded module with 2
  //   arguments: (1) the module name, (2) the loaded module in a format
  //   supported by `WebAssembly.compile` or `WebAssembly.compileStreaming`.
  //   The callback returns a Promise that resolves when the module is
  //   instantiated.
  //   loadDeferredId should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  async instantiate(additionalImports, {loadDeferredModules, loadDeferredId} = {}) {
    let dartInstance;

    // Prints to the console
    function printToConsole(value) {
      if (typeof dartPrint == "function") {
        dartPrint(value);
        return;
      }
      if (typeof console == "object" && typeof console.log != "undefined") {
        console.log(value);
        return;
      }
      if (typeof print == "function") {
        print(value);
        return;
      }

      throw "Unable to print message: " + value;
    }

    // A special symbol attached to functions that wrap Dart functions.
    const jsWrappedDartFunctionSymbol = Symbol("JSWrappedDartFunction");

    function finalizeWrapper(dartFunction, wrapped) {
      wrapped.dartFunction = dartFunction;
      wrapped[jsWrappedDartFunctionSymbol] = true;
      return wrapped;
    }

    // Imports
    const dart2wasm = {
            AB: Object.is,
      AC: x0 => new Worker(x0),
      AD: (o, start, length) => new Float64Array(o.buffer, o.byteOffset + start, length),
      AE: x0 => x0.pathname,
      AF: (a, s, e) => a.slice(s, e),
      B: s => printToConsole(s),
      BB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const setValue = dartInstance.exports.$wasmI8ArraySet;
        for (let i = 0; i < length; i++) {
          setValue(wasmArray, wasmArrayOffset + i, jsArray[jsArrayOffset + i]);
        }
      },
      BC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      BD: (o, start, length) => new Float32Array(o.buffer, o.byteOffset + start, length),
      BE: (o, p) => p in o,
      BF: (a, i, v) => a[i] = v,
      C: (exn) => {
        let stackString = exn.toString();
        let frames = stackString.split('\n');
        let drop = 4;
        if (frames[0].startsWith('Error')) {
            drop += 1;
        }
        return frames.slice(drop).join('\n');
      },
      CB: (o, start, length) => new Uint8Array(o.buffer, o.byteOffset + start, length),
      CC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      CD: (o, start, length) => new Uint32Array(o.buffer, o.byteOffset + start, length),
      CE: () => globalThis.crossOriginIsolated,
      CF: (a, l) => a.length = l,
      D: () => new Error().stack,
      DB: (x0,x1) => x0.test(x1),
      DC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      DD: (o, start, length) => new Int32Array(o.buffer, o.byteOffset + start, length),
      DE: s => s.trimRight(),
      DF: (a, i) => a.splice(i, 1),
      E: Function.prototype.call.bind(Number.prototype.toString),
      EB: Function.prototype.call.bind(String.prototype.toLowerCase),
      EC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      ED: (o, start, length) => new Uint16Array(o.buffer, o.byteOffset + start, length),
      EE: (x0,x1,x2) => globalThis.Atomics.store(x0,x1,x2),
      EF: (a, i) => a.splice(i, 1)[0],
      F: Function.prototype.call.bind(BigInt.prototype.toString),
      FB: (x0,x1) => x0[x1],
      FC: () => new Array(),
      FD: (o, start, length) => new Int16Array(o.buffer, o.byteOffset + start, length),
      FE: x0 => x0.length,
      FF: a => a.pop(),
      G: s => JSON.stringify(s),
      GB: (o, p, r) => o.replace(p, () => r),
      GC: (x0,x1,x2) => x0.postMessage(x1,x2),
      GD: (o, start, length) => new Uint8ClampedArray(o.buffer, o.byteOffset + start, length),
      GE: (x0,x1) => globalThis.Atomics.load(x0,x1),
      GF: (a, s, e) => a.splice(s, e),
      H: Function.prototype.call.bind(Number.prototype.toString),
      HB: (o, p, r) => o.replaceAll(p, () => r),
      HC: x0 => x0.close(),
      HD: (o, start, length) => new Int8Array(o.buffer, o.byteOffset + start, length),
      HE: (x0,x1,x2,x3) => globalThis.Atomics.compareExchange(x0,x1,x2,x3),
      HF: (a, l) => a.length = l,
      I: Function.prototype.call.bind(String.prototype.indexOf),
      IB: () => {
        return typeof process != "undefined" &&
               Object.prototype.toString.call(process) == "[object process]" &&
               process.platform == "win32"
      },
      IC: x0 => x0.terminate(),
      ID: (constructor, args) => {
        const factoryFunction = constructor.bind.apply(
            constructor, [null, ...args]);
        return new factoryFunction();
      },
      IE: x0 => new SharedArrayBuffer(x0),
      IF: (a, b) => a == b ? 0 : (a > b ? 1 : -1),
      J: (s, p, i) => s.lastIndexOf(p, i),
      JB: () => {
        // On browsers return `globalThis.location.href`
        if (globalThis.location != null) {
          return globalThis.location.href;
        }
        return null;
      },
      JC: x0 => globalThis.URL.revokeObjectURL(x0),
      JD: o => [o],
      JE: x0 => new Int32Array(x0),
      JF: (a, s) => a.join(s),
      K: o => o,
      KB: o => String(o),
      KC: (x0,x1) => x0.push(x1),
      KD: (o0, o1) => [o0, o1],
      KE: (o, offsetInBytes, lengthInBytes) => {
        var dst = new ArrayBuffer(lengthInBytes);
        new Uint8Array(dst).set(new Uint8Array(o, offsetInBytes, lengthInBytes));
        return new DataView(dst);
      },
      L: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'number') return 1;
        return 2;
      },
      LB: x0 => x0.length,
      LC: () => new Map(),
      LD: (o0, o1, o2) => [o0, o1, o2],
      LE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      M: x0 => x0.index,
      MB: s => s.trim(),
      MC: (x0,x1,x2) => x0.set(x1,x2),
      MD: (o0, o1, o2, o3) => [o0, o1, o2, o3],
      ME: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      N: o => o === undefined,
      NB: (o, p) => p in o,
      NC: () => new Set(),
      ND: () => globalThis,
      NE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      O: (x0,x1) => x0.exec(x1),
      OB: o => typeof o === 'function' && o[jsWrappedDartFunctionSymbol] === true,
      OC: (x0,x1) => x0.add(x1),
      OD: x0 => globalThis.BigInt(x0),
      OE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      P: (x0,x1) => { x0.lastIndex = x1 },
      PB: f => f.dartFunction,
      PC: () => ({}),
      PD: (o, c) => o instanceof c,
      PE: (x0,x1) => x0.postMessage(x1),
      Q: o => o,
      QB: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      QC: (o, p, v) => o[p] = v,
      QD: x0 => x0.buffer,
      QE: x0 => x0.message,
      R: (s, m) => {
        try {
          return new RegExp(s, m);
        } catch (e) {
          return String(e);
        }
      },
      RB: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      RC: () => [],
      RD: (o) => {
        return o instanceof Object.getPrototypeOf(Int8Array);
      },
      RE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      S: o => o instanceof RegExp,
      SB: (p, s, f) => p.then(s, (e) => f(e, e === undefined)),
      SC: (a, i) => a.push(i),
      SD: (x0,x1) => globalThis.Object.is(x0,x1),
      SE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      T: (string, times) => string.repeat(times),
      TB: Function.prototype.call.bind(Object.getOwnPropertyDescriptor(DataView.prototype, 'byteLength').get),
      TC: x0 => new Int8Array(x0),
      TD: (x0,x1) => { x0.onmessage = x1 },
      TE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      U: o => o,
      UB: o => o.buffer,
      UC: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI8ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      UD: (x0,x1,x2) => x0.postMessage(x1,x2),
      UE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      V: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'boolean') return 1;
        return 2;
      },
      VB: (l, r) => l === r,
      VC: x0 => new Uint8Array(x0),
      VD: (x0,x1) => x0.postMessage(x1),
      VE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      W: x0 => x0.dotAll,
      WB: (o) => new DataView(o.buffer, o.byteOffset, o.byteLength),
      WC: x0 => new Uint8ClampedArray(x0),
      WD: s => new Date(s * 1000).getTimezoneOffset() * 60,
      WE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      X: x0 => x0.unicode,
      XB: Function.prototype.call.bind(DataView.prototype.setFloat64),
      XC: x0 => new Int16Array(x0),
      XD: Date.now,
      XE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      Y: x0 => x0.ignoreCase,
      YB: Function.prototype.call.bind(DataView.prototype.getFloat64),
      YC: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI16ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      YD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      YE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      Z: x0 => x0.multiline,
      ZB: Function.prototype.call.bind(DataView.prototype.getFloat32),
      ZC: x0 => new Uint16Array(x0),
      ZD: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      ZE: x0 => x0.byteLength,
      a: (exn) => {
        if (exn instanceof Error) {
          return exn.stack;
        } else {
          return null;
        }
      },
      aB: Function.prototype.call.bind(DataView.prototype.setFloat32),
      aC: x0 => new Int32Array(x0),
      aD: (x0,x1) => { x0.onmessageerror = x1 },
      aE: x0 => x0.userAgent,
      b: (c) =>
      queueMicrotask(() => dartInstance.exports.$invokeCallback(c)),
      bB: Function.prototype.call.bind(DataView.prototype.setUint32),
      bC: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      bD: (x0,x1) => x0.at(x1),
      bE: x0 => x0.navigator,
      c: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      cB: Function.prototype.call.bind(DataView.prototype.getUint32),
      cC: x0 => new Uint32Array(x0),
      cD: x0 => x0.entries(),
      cE: x0 => x0.pop(),
      d: (x0,x1,x2) => x0.postMessage(x1,x2),
      dB: Function.prototype.call.bind(DataView.prototype.getInt32),
      dC: x0 => new Float32Array(x0),
      dD: x0 => x0.values(),
      dE: x0 => x0.flags,
      e: x0 => x0.origin,
      eB: Function.prototype.call.bind(DataView.prototype.setInt32),
      eC: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      eD: (o) => !!o,
      eE: s => {
        if (/[[\]{}()*+?.\\^$|]/.test(s)) {
            s = s.replace(/[[\]{}()*+?.\\^$|]/g, '\\$&');
        }
        return s;
      },
      f: x0 => x0.location,
      fB: Function.prototype.call.bind(DataView.prototype.getUint16),
      fC: x0 => new Float64Array(x0),
      fD: (o, m, a) => o[m].apply(o, a),
      fE: (x0,x1) => x0.error(x1),
      g: x0 => x0.parent,
      gB: Function.prototype.call.bind(DataView.prototype.setUint16),
      gC: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmF64ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      gD: x0 => x0.length,
      gE: () => globalThis.console,
      h: (x0,x1,x2,x3) => x0.addEventListener(x1,x2,x3),
      hB: Function.prototype.call.bind(DataView.prototype.getInt16),
      hC: x0 => new ArrayBuffer(x0),
      hD: x0 => x0.toString(),
      hE: o => {
        const proto = Object.getPrototypeOf(o);
        return proto === Object.prototype || proto === null;
      },
      i: b => !!b,
      iB: Function.prototype.call.bind(DataView.prototype.setInt16),
      iC: (x0,x1,x2) => new Uint8Array(x0,x1,x2),
      iD: x0 => x0.getTime(),
      iE: o => Object.keys(o),
      j: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      jB: Function.prototype.call.bind(DataView.prototype.getUint8),
      jC: (x0,x1,x2) => new DataView(x0,x1,x2),
      jD: (o, t) => typeof o === t,
      jE: x0 => x0.data,
      k: x0 => x0.random(),
      kB: Function.prototype.call.bind(DataView.prototype.setUint8),
      kC: (o, p) => o[p],
      kD: x0 => x0.port1,
      kE: (o, p, v) => o[p] = v,
      l: () => globalThis.Math,
      lB: Function.prototype.call.bind(DataView.prototype.getInt8),
      lC: (b, o) => new DataView(b, o),
      lD: x0 => x0.port2,
      lE: (x0,x1) => x0.getElementsByClassName(x1),
      m: (x0,x1) => x0.remove(x1),
      mB: Function.prototype.call.bind(DataView.prototype.setInt8),
      mC: (b, o, l) => new DataView(b, o, l),
      mD: (x0,x1) => { x0.onmessage = x1 },
      mE: x0 => x0.innerText,
      n: (x0,x1) => x0.add(x1),
      nB: (o, i) => o[i],
      nC: x0 => new Array(x0),
      nD: (x0,x1) => { x0.onmessageerror = x1 },
      nE: (x0,x1) => x0.item(x1),
      o: x0 => x0.scrollIntoView(),
      oB: o => o.length,
      oC: (x0,x1,x2) => { x0[x1] = x2 },
      oD: (x0,x1) => { x0.onerror = x1 },
      oE: x0 => x0.length,
      p: x0 => x0.classList,
      pB: o => {
        if (o === undefined) return 1;
        var type = typeof o;
        if (type === 'boolean') return 2;
        if (type === 'number') return 3;
        if (type === 'string') return 4;
        if (o instanceof Array) return 5;
        if (ArrayBuffer.isView(o)) {
          if (o instanceof Int8Array) return 6;
          if (o instanceof Uint8Array) return 7;
          if (o instanceof Uint8ClampedArray) return 8;
          if (o instanceof Int16Array) return 9;
          if (o instanceof Uint16Array) return 10;
          if (o instanceof Int32Array) return 11;
          if (o instanceof Uint32Array) return 12;
          if (o instanceof Float32Array) return 13;
          if (o instanceof Float64Array) return 14;
          if (o instanceof DataView) return 15;
        }
        if (o instanceof ArrayBuffer) return 16;
        // Feature check for `SharedArrayBuffer` before doing a type-check.
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
            return 17;
        }
        if (o instanceof Promise) return 18;
        return 19;
      },
      pC: o => o.byteOffset,
      pD: x0 => x0.lineno,
      pE: (x0,x1) => x0.createElement(x1),
      q: x0 => x0.parentElement,
      qB: (o, p) => o[p],
      qC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float64Array) return 1;
        return 2;
      },
      qD: x0 => x0.filename,
      qE: () => globalThis.window,
      r: (x0,x1) => { x0.innerHTML = x1 },
      rB: x0 => x0.groups,
      rC: (t, s) => t.set(s),
      rD: (x0,x1) => globalThis.fetch(x0,x1),
      rE: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      s: (x0,x1) => x0.appendChild(x1),
      sB: (string, token) => string.split(token),
      sC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float32Array) return 1;
        return 2;
      },
      sD: x0 => x0.status,
      sE: (x0,x1) => { x0.onscroll = x1 },
      t: (x0,x1,x2) => x0.scrollTo(x1,x2),
      tB: (handle) => clearTimeout(handle),
      tC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint32Array) return 1;
        return 2;
      },
      tD: x0 => x0.ok,
      tE: x0 => x0.clientHeight,
      u: x0 => x0.scrollHeight,
      uB: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      uC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int32Array) return 1;
        return 2;
      },
      uD: x0 => ({type: x0}),
      uE: x0 => x0.scrollTop,
      v: (handle) => clearInterval(handle),
      vB: (x0,x1,x2,x3) => x0.removeEventListener(x1,x2,x3),
      vC: o => o instanceof Uint16Array,
      vD: (x0,x1) => new Blob(x0,x1),
      vE: (x0,x1) => x0.querySelector(x1),
      w: (ms, c) =>
      setInterval(() => dartInstance.exports.$invokeCallback(c), ms),
      wB: () => Date.now(),
      wC: o => o instanceof Int16Array,
      wD: x0 => globalThis.URL.createObjectURL(x0),
      wE: () => globalThis.document,
      x: () => Date.now(),
      xB: () => typeof dartUseDateNowForTicks !== "undefined",
      xC: o => o instanceof Uint8ClampedArray,
      xD: (x0,x1) => x0.getRandomValues(x1),
      xE: (a, i) => a[i],
      y: (ms, c) =>
      setTimeout(() => dartInstance.exports.$invokeCallback(c),ms),
      yB: () => 1000 * performance.now(),
      yC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint8Array) return 1;
        return 2;
      },
      yD: () => globalThis.crypto,
      yE: a => a.length,
      z: s => s.toUpperCase(),
      zB: () => new MessageChannel(),
      zC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int8Array) return 1;
        return 2;
      },
      zD: l => new DataView(new ArrayBuffer(l)),
      zE: o => o instanceof Array,

    };

    const baseImports = {
      _: dart2wasm,
      Math: Math,
      Date: Date,
      Object: Object,
      Array: Array,
      Reflect: Reflect,
      WebAssembly: {
        JSTag: WebAssembly.JSTag,
      },
      "": new Proxy({}, { get(_, prop) { return prop; } }),

    };

    const jsStringPolyfill = {
      "charCodeAt": (s, i) => s.charCodeAt(i),
      "compare": (s1, s2) => {
        if (s1 < s2) return -1;
        if (s1 > s2) return 1;
        return 0;
      },
      "concat": (s1, s2) => s1 + s2,
      "equals": (s1, s2) => s1 === s2,
      "fromCharCode": (i) => String.fromCharCode(i),
      "length": (s) => s.length,
      "substring": (s, a, b) => s.substring(a, b),
      "fromCharCodeArray": (a, start, end) => {
        if (end <= start) return '';

        const read = dartInstance.exports.$wasmI16ArrayGet;
        let result = '';
        let index = start;
        const chunkLength = Math.min(end - index, 500);
        let array = new Array(chunkLength);
        while (index < end) {
          const newChunkLength = Math.min(end - index, 500);
          for (let i = 0; i < newChunkLength; i++) {
            array[i] = read(a, index++);
          }
          if (newChunkLength < chunkLength) {
            array = array.slice(0, newChunkLength);
          }
          result += String.fromCharCode(...array);
        }
        return result;
      },
      "intoCharCodeArray": (s, a, start) => {
        if (s === '') return 0;

        const write = dartInstance.exports.$wasmI16ArraySet;
        for (var i = 0; i < s.length; ++i) {
          write(a, start++, s.charCodeAt(i));
        }
        return s.length;
      },
      "test": (s) => typeof s == "string",
    };


    

    dartInstance = await WebAssembly.instantiate(this.module, {
      ...baseImports,
      ...additionalImports,
      
      "wasm:js-string": jsStringPolyfill,
    });

    return new InstantiatedApp(this, dartInstance);
  }
}

class InstantiatedApp {
  constructor(compiledApp, instantiatedModule) {
    this.compiledApp = compiledApp;
    this.instantiatedModule = instantiatedModule;
  }

  // Call the main function with the given arguments.
  invokeMain(...args) {
    this.instantiatedModule.exports.$invokeMain(args);
  }
}

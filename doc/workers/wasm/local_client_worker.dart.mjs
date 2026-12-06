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
            AB: Function.prototype.call.bind(DataView.prototype.getUint8),
      AC: (o) => {
        return o instanceof Object.getPrototypeOf(Int8Array);
      },
      AD: (x0,x1,x2) => globalThis.Atomics.store(x0,x1,x2),
      B: s => printToConsole(s),
      BB: (o) => new DataView(o.buffer, o.byteOffset, o.byteLength),
      BC: (x0,x1) => globalThis.Object.is(x0,x1),
      BD: x0 => x0.length,
      C: Function.prototype.call.bind(Number.prototype.toString),
      CB: Function.prototype.call.bind(DataView.prototype.getFloat64),
      CC: o => o,
      CD: x0 => new SharedArrayBuffer(x0),
      D: Function.prototype.call.bind(BigInt.prototype.toString),
      DB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float64Array) return 1;
        return 2;
      },
      DC: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'boolean') return 1;
        return 2;
      },
      DD: s => s.trim(),
      E: (exn) => {
        let stackString = exn.toString();
        let frames = stackString.split('\n');
        let drop = 4;
        if (frames[0].startsWith('Error')) {
            drop += 1;
        }
        return frames.slice(drop).join('\n');
      },
      EB: Function.prototype.call.bind(DataView.prototype.setFloat64),
      EC: s => new Date(s * 1000).getTimezoneOffset() * 60,
      ED: (x0,x1) => globalThis.Atomics.load(x0,x1),
      F: () => new Error().stack,
      FB: (t, s) => t.set(s),
      FC: Date.now,
      FD: x0 => x0.port2,
      G: s => JSON.stringify(s),
      GB: Function.prototype.call.bind(DataView.prototype.setFloat32),
      GC: (x0,x1) => { x0.onmessage = x1 },
      GD: (x0,x1) => { x0.onmessage = x1 },
      H: Function.prototype.call.bind(Number.prototype.toString),
      HB: Function.prototype.call.bind(DataView.prototype.getFloat32),
      HC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      HD: x0 => x0.port1,
      I: Function.prototype.call.bind(String.prototype.indexOf),
      IB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float32Array) return 1;
        return 2;
      },
      IC: (c) =>
      queueMicrotask(() => dartInstance.exports.$invokeCallback(c)),
      ID: () => globalThis.self,
      J: (s, p, i) => s.lastIndexOf(p, i),
      JB: Function.prototype.call.bind(DataView.prototype.getUint32),
      JC: x0 => x0.close(),
      K: (exn) => {
        if (exn instanceof Error) {
          return exn.stack;
        } else {
          return null;
        }
      },
      KB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint32Array) return 1;
        return 2;
      },
      KC: x0 => x0.close(),
      L: o => o === undefined,
      LB: Function.prototype.call.bind(DataView.prototype.getInt32),
      LC: (x0,x1) => x0.postMessage(x1),
      M: o => String(o),
      MB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int32Array) return 1;
        return 2;
      },
      MC: (x0,x1,x2) => x0.postMessage(x1,x2),
      N: () => new MessageChannel(),
      NB: o => o instanceof Uint16Array,
      NC: (o, p) => p in o,
      O: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      OB: Function.prototype.call.bind(DataView.prototype.getUint16),
      OC: () => globalThis.window,
      P: () => new Array(),
      PB: o => o instanceof Int16Array,
      PC: () => globalThis.crossOriginIsolated,
      Q: (x0,x1,x2) => x0.postMessage(x1,x2),
      QB: Function.prototype.call.bind(DataView.prototype.getInt16),
      QC: x0 => new Int32Array(x0),
      R: (x0,x1) => x0.push(x1),
      RB: o => o instanceof Uint8ClampedArray,
      RC: (a, i, v) => a[i] = v,
      S: () => new Map(),
      SB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint8Array) return 1;
        return 2;
      },
      SC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      T: (x0,x1,x2) => x0.set(x1,x2),
      TB: Function.prototype.call.bind(DataView.prototype.setInt32),
      TC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      U: () => new Set(),
      UB: Function.prototype.call.bind(DataView.prototype.setUint32),
      UC: (x0,x1) => { x0.onmessageerror = x1 },
      V: (x0,x1) => x0.add(x1),
      VB: Function.prototype.call.bind(DataView.prototype.setInt16),
      VC: (x0,x1) => x0.at(x1),
      W: () => ({}),
      WB: Function.prototype.call.bind(DataView.prototype.setUint16),
      WC: x0 => x0.entries(),
      X: (o, p, v) => o[p] = v,
      XB: Function.prototype.call.bind(DataView.prototype.setUint8),
      XC: x0 => x0.values(),
      Y: () => [],
      YB: Function.prototype.call.bind(DataView.prototype.setInt8),
      YC: o => {
        const proto = Object.getPrototypeOf(o);
        return proto === Object.prototype || proto === null;
      },
      Z: (a, i) => a.push(i),
      ZB: Function.prototype.call.bind(DataView.prototype.getInt8),
      ZC: o => Object.keys(o),
      a: x0 => x0.random(),
      aB: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int8Array) return 1;
        return 2;
      },
      aC: o => typeof o === 'function' && o[jsWrappedDartFunctionSymbol] === true,
      b: o => o,
      bB: o => o,
      bC: f => f.dartFunction,
      c: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'number') return 1;
        return 2;
      },
      cB: (o, start, length) => new Float64Array(o.buffer, o.byteOffset + start, length),
      cC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      d: () => globalThis.Math,
      dB: (o, start, length) => new Float32Array(o.buffer, o.byteOffset + start, length),
      dC: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      e: b => !!b,
      eB: (o, start, length) => new Uint32Array(o.buffer, o.byteOffset + start, length),
      eC: (p, s, f) => p.then(s, (e) => f(e, e === undefined)),
      f: x0 => new Int8Array(x0),
      fB: (o, start, length) => new Int32Array(o.buffer, o.byteOffset + start, length),
      fC: (o, i) => o[i],
      g: x0 => new Uint8Array(x0),
      gB: (o, start, length) => new Uint16Array(o.buffer, o.byteOffset + start, length),
      gC: o => o.length,
      h: x0 => new Uint8ClampedArray(x0),
      hB: (o, start, length) => new Int16Array(o.buffer, o.byteOffset + start, length),
      hC: o => {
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
      i: x0 => new Int16Array(x0),
      iB: (o, start, length) => new Uint8ClampedArray(o.buffer, o.byteOffset + start, length),
      iC: (o) => !!o,
      j: x0 => new Uint16Array(x0),
      jB: (o, start, length) => new Uint8Array(o.buffer, o.byteOffset + start, length),
      jC: (o, m, a) => o[m].apply(o, a),
      k: x0 => new Int32Array(x0),
      kB: (o, start, length) => new Int8Array(o.buffer, o.byteOffset + start, length),
      kC: x0 => x0.length,
      l: x0 => new Uint32Array(x0),
      lB: (l, r) => l === r,
      lC: x0 => x0.toString(),
      m: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      mB: (constructor, args) => {
        const factoryFunction = constructor.bind.apply(
            constructor, [null, ...args]);
        return new factoryFunction();
      },
      mC: x0 => x0.getTime(),
      n: x0 => new Float32Array(x0),
      nB: o => [o],
      nC: (x0,x1) => x0[x1],
      o: x0 => new Float64Array(x0),
      oB: (o0, o1) => [o0, o1],
      oC: x0 => x0.length,
      p: x0 => new ArrayBuffer(x0),
      pB: (o0, o1, o2) => [o0, o1, o2],
      pC: (x0,x1) => x0.exec(x1),
      q: (x0,x1,x2) => new Uint8Array(x0,x1,x2),
      qB: (o0, o1, o2, o3) => [o0, o1, o2, o3],
      qC: x0 => x0.flags,
      r: (x0,x1,x2) => new DataView(x0,x1,x2),
      rB: (o, p) => o[p],
      rC: (s, m) => {
        try {
          return new RegExp(s, m);
        } catch (e) {
          return String(e);
        }
      },
      s: (o, p) => o[p],
      sB: () => globalThis,
      sC: o => o instanceof RegExp,
      t: x0 => new Array(x0),
      tB: x0 => globalThis.BigInt(x0),
      tC: (o, t) => typeof o === t,
      u: (x0,x1,x2) => { x0[x1] = x2 },
      uB: (o, c) => o instanceof c,
      uC: Function.prototype.call.bind(String.prototype.toLowerCase),
      v: Function.prototype.call.bind(Object.getOwnPropertyDescriptor(DataView.prototype, 'byteLength').get),
      vB: (string, token) => string.split(token),
      vC: Object.is,
      w: o => o.buffer,
      wB: o => o instanceof Array,
      wC: (string, times) => string.repeat(times),
      x: (b, o) => new DataView(b, o),
      xB: (a, i) => a[i],
      xC: (x0,x1) => x0.getRandomValues(x1),
      y: (b, o, l) => new DataView(b, o, l),
      yB: a => a.length,
      yC: () => globalThis.crypto,
      z: o => o.byteOffset,
      zB: x0 => x0.buffer,
      zC: l => new DataView(new ArrayBuffer(l)),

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

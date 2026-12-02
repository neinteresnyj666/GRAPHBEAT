(() => {
  const workerUrl = new URL('guitar_pro_worker.mjs', document.currentScript.src);
  window.GraphBeatGuitarPro = {
    read(bytes) {
      return new Promise((resolve, reject) => {
        const worker = new Worker(workerUrl, {type: 'module'});
        const finish = (error, value) => {
          clearTimeout(timer);
          worker.terminate();
          if (error) reject(new Error(error));
          else resolve(value);
        };
        const timer = setTimeout(() => finish('Guitar Pro import timed out.'), 20000);
        worker.onmessage = ({data}) => finish(data.error, data.score);
        worker.onerror = () => finish('Could not start the Guitar Pro parser.');
        worker.onmessageerror = () => finish('Could not read the Guitar Pro parser result.');
        try { worker.postMessage(bytes); }
        catch (error) { finish(error.message); }
      });
    },
  };
})();

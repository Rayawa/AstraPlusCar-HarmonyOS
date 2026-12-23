import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MjpegParser } from './MjpegParser';

interface PreviewRequest {
  task: http.HttpRequest;
  expiry: number;
  finish: () => void;
}

interface PendingFrame {
  jpeg: ArrayBuffer;
  receivedAt: number;
}

interface RetiredFrame {
  map: image.PixelMap;
  releaseAt: number;
}

/** One decoder, a bounded fresh-frame queue, and short MJPEG segments. */
export class CameraStream {
  private task: http.HttpRequest | null = null;
  private frameTasks: PreviewRequest[] = [];
  private frameTimer: number = -1;
  private acceptedFrame: number = -1;
  private lastSequenceAt: number = 0;
  private lastSegmentAt: number = 0;
  private receivedParts: number = 0;
  private acceptedParts: number = 0;
  private segmentCount: number = 0;
  private reportBytes: number = 0;
  private generation: number = 0;
  private pending: PendingFrame[] = [];
  private decoding: boolean = false;
  private resumeDecode: (() => void) | null = null;
  private parser: MjpegParser = new MjpegParser();
  private watchdog: number = -1;
  private lastFrameAt: number = 0;
  private lastDataAt: number = 0;
  private receivedBytes: number = 0;
  private startedAt: number = 0;
  private watchdogAt: number = 0;
  private watchdogGap: number = 0;
  private displayed: image.PixelMap | null = null;
  private retired: RetiredFrame[] = [];
  private releaseTimer: number = -1;
  private count: number = 0;
  private reportAt: number = 0;
  private longestFrameGap: number = 0;
  private frameErrors: number = 0;

  start(url: string, onFrame: (frame: image.PixelMap) => void,
    onRate: (fps: number) => void, onFailure: (message: string) => void,
    segmented: boolean = false): void {
    this.stop();
    const current = this.generation;
    this.lastFrameAt = this.reportAt = Date.now();
    this.startedAt = this.watchdogAt = this.lastFrameAt;
    this.watchdogGap = 0;
    this.lastDataAt = this.lastFrameAt;
    this.receivedBytes = this.reportBytes = 0;
    this.receivedParts = this.acceptedParts = this.segmentCount = 0;
    this.count = 0;
    this.longestFrameGap = this.frameErrors = 0;
    const fail = (message: string): void => {
      if (current !== this.generation) { return; }
      hilog.warn(0x0000, 'AstraCamera',
        'preview stopped: %{public}s; bytes=%{public}s dataAge=%{public}s decoding=%{public}s duration=%{public}s tickGap=%{public}s',
        message, this.receivedBytes.toString(), (Date.now() - this.lastDataAt).toString(),
        this.decoding.toString(), (Date.now() - this.startedAt).toString(), this.watchdogGap.toString());
      this.stop();
      onFailure(message);
    };
    this.resumeDecode = () => { this.decode(current, onFrame, onRate, fail); };
    this.watchdog = setInterval(() => {
      const now = Date.now();
      this.watchdogGap = now - this.watchdogAt;
      this.watchdogAt = now;
      if (now - this.lastFrameAt > 2000) { fail('视频串流超时'); }
    }, 500);
    if (segmented) {
      hilog.info(0x0000, 'AstraCamera', 'preview mode=adaptive-segments');
      this.acceptedFrame = -1;
      this.lastSequenceAt = Date.now();
      this.lastSegmentAt = this.lastSequenceAt - 300;
      const limitMatch = /[?&]frames=(\d+)/.exec(url);
      const fpsMatch = /[?&]fps=(\d+)/.exec(url);
      const limit = limitMatch === null ? 12 : Number(limitMatch[1]);
      const fps = fpsMatch === null ? 30 : Number(fpsMatch[1]);
      const stallMs = Math.max(160, Math.ceil(3000 / fps));
      const renewMs = Math.max(100, Math.floor(limit * 1000 / fps - 100));
      const request = (): void => {
        if (current !== this.generation) { return; }
        this.requestSegment(url, current, onFrame, onRate, fail, limit, request);
      };
      request();
      // Prefetch near the expected end, even when NetworkKit batches complete
      // parts. A stall can bring the successor forward; a healthy successor
      // immediately retires the old request instead of running both to expiry.
      this.frameTimer = setInterval(() => {
        const now = Date.now();
        if (this.frameTasks.length === 0) {
          if (now - this.lastSegmentAt >= 100) { request(); }
        } else if (now - this.lastSequenceAt >= stallMs && now - this.lastSegmentAt >= stallMs) {
          if (this.frameTasks.length >= 2) { this.frameTasks[0].finish(); }
          request();
        } else if (this.frameTasks.length === 1 && now - this.lastSegmentAt >= renewMs) {
          request();
        }
      }, 50);
      return;
    }
    hilog.info(0x0000, 'AstraCamera', 'preview mode=mjpeg');
    const task = http.createHttp();
    this.task = task;
    task.on('dataReceive', (data: ArrayBuffer) => {
      if (current !== this.generation) { return; }
      this.lastDataAt = Date.now();
      this.receivedBytes += data.byteLength;
      try {
        const frame = this.parser.push(data);
        if (frame !== null) {
          this.enqueue(frame);
          this.decode(current, onFrame, onRate, fail);
        }
      } catch (error) { fail((error as Error).message); }
    });
    task.on('dataEnd', () => fail('视频串流已结束'));
    // LAN traffic must go directly to the car even when a system proxy is set.
    task.requestInStream(url, { method: http.RequestMethod.GET,
      header: { 'Accept': 'multipart/x-mixed-replace' }, usingCache: false,
      usingProxy: false, usingProtocol: http.HttpProtocol.HTTP1_1,
      connectTimeout: 2000, readTimeout: 0 }).then((code: number) => {
      if (code !== 200) { fail(`视频请求失败（HTTP ${code}）`); }
    }).catch((error: Error) => fail(`视频串流连接失败：${error.message}`));
  }

  private requestSegment(url: string, current: number,
    onFrame: (frame: image.PixelMap) => void, onRate: (fps: number) => void,
    fail: (message: string) => void, limit: number, nextSegment: () => void): void {
    if (current !== this.generation || this.frameTasks.length >= 2) { return; }
    const task = http.createHttp();
    const parser = new MjpegParser();
    const started = Date.now();
    this.lastSegmentAt = started;
    this.segmentCount++;
    const request: PreviewRequest = { task: task, expiry: -1, finish: () => {} };
    this.frameTasks.push(request);
    let closed: boolean = false;
    const finish = (): void => {
      if (closed) { return; }
      closed = true;
      if (request.expiry >= 0) { clearTimeout(request.expiry); }
      task.off('dataReceive');
      task.off('dataEnd');
      const index = this.frameTasks.indexOf(request);
      if (index >= 0) { this.frameTasks.splice(index, 1); task.destroy(); }
    };
    request.finish = finish;
    task.on('dataReceive', (data: ArrayBuffer) => {
      if (closed || current !== this.generation || Date.now() - started > 750) { return; }
      this.lastDataAt = Date.now();
      this.receivedBytes += data.byteLength;
      try {
        const previousParts = parser.completedParts;
        const jpeg = parser.push(data);
        this.receivedParts += parser.completedParts - previousParts;
        if (jpeg === null) { return; }
        if (!Number.isInteger(parser.sequence) || parser.sequence < 0) {
          fail('车端视频缺少帧序号，请更新车端服务');
          return;
        }
        // Overlap repeats source frames. Only a strictly newer source frame
        // can enter the decoder or renew the fresh-frame watchdog.
        if (parser.sequence > this.acceptedFrame) {
          this.acceptedFrame = parser.sequence;
          this.lastSequenceAt = Date.now();
          this.acceptedParts++;
          // Once a successor supplies a fresh frame, retire earlier requests.
          // This avoids carrying their redundant JPEGs over the WLAN.
          const index = this.frameTasks.indexOf(request);
          this.frameTasks.slice(0, index).forEach((older: PreviewRequest) => older.finish());
          this.enqueue(jpeg);
          this.decode(current, onFrame, onRate, fail);
        }
        // Prefetch only near a normal segment boundary. This keeps the
        // successor ready without sending overlapping segments indefinitely.
        if (parser.completedParts >= limit - 1 && this.frameTasks.length === 1 &&
          this.frameTasks[0] === request && Date.now() - started >= 100) {
          nextSegment();
        }
      } catch (error) { fail((error as Error).message); }
    });
    task.on('dataEnd', () => {
      finish();
      if (current === this.generation && this.frameTasks.length === 0 &&
        Date.now() - started >= 100) { nextSegment(); }
    });
    request.expiry = setTimeout(() => { this.frameErrors++; finish(); }, 900);
    task.requestInStream(url, {
      method: http.RequestMethod.GET, header: { 'Accept': 'multipart/x-mixed-replace' },
      usingCache: false, usingProxy: false, usingProtocol: http.HttpProtocol.HTTP1_1,
      connectTimeout: 800, readTimeout: 1000
    }).then((code: number) => {
      if (closed || current !== this.generation) { return; }
      if (code !== 200) { this.frameErrors++; finish(); }
    }).catch((error: Error) => {
      if (closed || current !== this.generation) { return; }
      this.frameErrors++;
      finish();
    });
  }

  private enqueue(jpeg: ArrayBuffer): void {
    // NetworkKit may deliver several fresh JPEGs in consecutive callbacks.
    // Absorb a small burst without building a latency-inducing backlog.
    if (this.pending.length >= 2) { this.pending.shift(); }
    this.pending.push({ jpeg: jpeg, receivedAt: Date.now() });
  }

  private async decode(current: number, onFrame: (frame: image.PixelMap) => void,
    onRate: (fps: number) => void, fail: (message: string) => void): Promise<void> {
    if (this.decoding) { return; }
    this.decoding = true;
    try {
      while (current === this.generation && this.pending.length > 0) {
        const pending = this.pending.shift();
        if (pending === undefined || Date.now() - pending.receivedAt > 80) { continue; }
        const source = image.createImageSource(pending.jpeg);
        let frame: image.PixelMap;
        try { frame = await source.createPixelMap({ desiredPixelFormat: image.PixelMapFormat.RGBA_8888 }); }
        finally { await source.release(); }
        if (current !== this.generation) { await frame.release(); break; }
        if (this.displayed !== null) {
          this.retired.push({ map: this.displayed, releaseAt: Date.now() + 120 });
        }
        this.displayed = frame;
        onFrame(frame);
        if (current !== this.generation) { break; }
        // Give ArkUI time to replace the previous image before releasing it.
        if (this.releaseTimer < 0) {
          this.releaseTimer = setTimeout(() => {
            this.releaseTimer = -1;
            this.releaseRetired();
          }, 120);
        }
        const now = Date.now();
        this.longestFrameGap = Math.max(this.longestFrameGap, now - this.lastFrameAt);
        this.lastFrameAt = now;
        this.count++;
        const elapsed = this.lastFrameAt - this.reportAt;
        if (elapsed >= 1000) {
          const fps = Math.round(this.count * 10000 / elapsed) / 10;
          onRate(fps);
          hilog.info(0x0000, 'AstraCamera',
            'decoded fps=%{public}s maxGap=%{public}s frameErrors=%{public}s parts=%{public}s accepted=%{public}s segments=%{public}s bytes=%{public}s',
            fps.toString(), this.longestFrameGap.toString(), this.frameErrors.toString(),
            this.receivedParts.toString(), this.acceptedParts.toString(), this.segmentCount.toString(),
            (this.receivedBytes - this.reportBytes).toString());
          this.receivedParts = this.acceptedParts = this.segmentCount = 0;
          this.reportBytes = this.receivedBytes;
          this.count = 0;
          this.longestFrameGap = this.frameErrors = 0;
          this.reportAt = this.lastFrameAt;
        }
      }
    } catch (error) { fail('视频解码失败'); }
    finally {
      this.decoding = false;
      // A replacement connection can receive a JPEG before the old decoder
      // finishes. Resume its current generation without waiting for another packet.
      if (this.pending.length > 0 && this.resumeDecode !== null) { this.resumeDecode(); }
    }
  }

  private releaseRetired(): void {
    const waiting: RetiredFrame[] = [];
    this.retired.forEach((frame: RetiredFrame) => {
      if (frame.releaseAt <= Date.now()) { frame.map.release().catch(() => {}); }
      else { waiting.push(frame); }
    });
    this.retired = waiting;
    if (waiting.length > 0 && this.releaseTimer < 0) {
      this.releaseTimer = setTimeout(() => { this.releaseTimer = -1; this.releaseRetired(); }, 120);
    }
  }

  stop(): void {
    ++this.generation;
    this.resumeDecode = null;
    if (this.watchdog >= 0) { clearInterval(this.watchdog); this.watchdog = -1; }
    if (this.frameTimer >= 0) { clearInterval(this.frameTimer); this.frameTimer = -1; }
    this.frameTasks.slice().forEach((request: PreviewRequest) => request.finish());
    this.frameTasks = [];
    if (this.task !== null) {
      this.task.off('dataReceive');
      this.task.off('dataEnd');
      this.task.destroy();
      this.task = null;
    }
    this.pending = [];
    this.parser.reset();
    if (this.displayed !== null) {
      this.retired.push({ map: this.displayed, releaseAt: Date.now() + 120 });
      this.displayed = null;
    }
    if (this.releaseTimer >= 0) { clearTimeout(this.releaseTimer); }
    this.releaseTimer = setTimeout(() => { this.releaseTimer = -1; this.releaseRetired(); }, 120);
  }
}

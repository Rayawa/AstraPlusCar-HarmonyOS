/** Parse multipart frames by Content-Length, including split headers/JPEGs. */
export class MjpegParser {
  private readonly header: Uint8Array = new Uint8Array(8196);
  private headerLength: number = 0;
  private frame: Uint8Array | null = null;
  private frameOffset: number = 0;
  private partSequence: number = -1;
  sequence: number = -1;
  completedParts: number = 0;
  private readonly maxFrameBytes: number = 1024 * 1024;

  reset(): void {
    this.headerLength = this.frameOffset = this.completedParts = 0;
    this.frame = null;
    this.partSequence = this.sequence = -1;
  }

  push(chunk: ArrayBuffer): ArrayBuffer | null {
    const bytes = new Uint8Array(chunk);
    let offset: number = 0;
    let latest: ArrayBuffer | null = null;
    while (offset < bytes.length) {
      if (this.frame === null) {
        // Reuse the bounded header buffer even when its terminator is split.
        if (this.headerLength >= this.header.length) {
          throw new Error('视频流头部无效');
        }
        this.header[this.headerLength++] = bytes[offset++];
        const n = this.headerLength;
        if (n < 4 || this.header[n - 4] !== 13 || this.header[n - 3] !== 10 ||
          this.header[n - 2] !== 13 || this.header[n - 1] !== 10) { continue; }
        let header: string = '';
        for (let i = 0; i < n - 4; i++) { header += String.fromCharCode(this.header[i]); }
        const length = /Content-Length:\s*(\d+)/i.exec(header);
        if (length === null || !header.includes('image/jpeg')) { throw new Error('视频流格式无效'); }
        const frameLength = Number(length[1]);
        const sequence = /X-Frame-Sequence:\s*(\d+)/i.exec(header);
        this.partSequence = sequence === null ? -1 : Number(sequence[1]);
        if (frameLength <= 0 || frameLength > this.maxFrameBytes) { throw new Error('视频帧长度无效'); }
        // The decoder owns this JPEG after publication. Allocate exactly once
        // per part instead of copying the growing frame on every TCP callback.
        this.frame = new Uint8Array(frameLength);
        this.frameOffset = this.headerLength = 0;
      } else {
        const count = Math.min(this.frame.length - this.frameOffset, bytes.length - offset);
        this.frame.set(bytes.subarray(offset, offset + count), this.frameOffset);
        this.frameOffset += count;
        offset += count;
        if (this.frameOffset === this.frame.length) {
          latest = this.frame.buffer as ArrayBuffer;
          this.sequence = this.partSequence;
          this.completedParts++;
          this.frame = null;
          this.frameOffset = 0;
        }
      }
    }
    // Multiple complete frames in a callback: decode only the newest one.
    return latest;
  }
}

import { MapPoint, MapPose } from './PhoneApi';
import activity from './room_activity.json';

/** Pixel calibration after cropping the original plan at (170, 265). The physical map frame is unchanged. */
export class RoomMap {
  static readonly id: string = '704sdi-final-v1';
  static readonly width: number = 1445;
  static readonly height: number = 1020;
  static readonly originX: number = 160;
  static readonly originY: number = 1014;
  static readonly pixelsPerMetre: number = 148;
  static readonly outer: MapPoint[] = activity.outer;
  static readonly holes: MapPoint[][] = activity.holes;

  /** Ray casting includes the boundary; an inner boundary belongs to its obstacle. */
  static contains(point: MapPoint, ring: MapPoint[]): boolean {
    let inside = false;
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const a = ring[j];
      const b = ring[i];
      const cross = (point.x - a.x) * (b.y - a.y) - (point.y - a.y) * (b.x - a.x);
      if (Math.abs(cross) < 1e-8 &&
        point.x >= Math.min(a.x, b.x) - 1e-8 && point.x <= Math.max(a.x, b.x) + 1e-8 &&
        point.y >= Math.min(a.y, b.y) - 1e-8 && point.y <= Math.max(a.y, b.y) + 1e-8) {
        return true;
      }
      if ((a.y > point.y) !== (b.y > point.y) &&
        point.x < a.x + (point.y - a.y) * (b.x - a.x) / (b.y - a.y)) {
        inside = !inside;
      }
    }
    return inside;
  }

  static isActivityPoint(point: MapPoint): boolean {
    return Number.isFinite(point.x) && Number.isFinite(point.y) &&
      RoomMap.contains(point, RoomMap.outer) &&
      !RoomMap.holes.some((ring: MapPoint[]) => RoomMap.contains(point, ring));
  }

  static toImage(point: MapPoint): MapPoint {
    return { x: (RoomMap.originX + point.x * RoomMap.pixelsPerMetre) / RoomMap.width,
      y: (RoomMap.originY - point.y * RoomMap.pixelsPerMetre) / RoomMap.height };
  }

  static fromImage(x: number, y: number): MapPoint {
    return { x: (x * RoomMap.width - RoomMap.originX) / RoomMap.pixelsPerMetre,
      y: (RoomMap.originY - y * RoomMap.height) / RoomMap.pixelsPerMetre };
  }

  static validPose(pose: MapPose): boolean {
    if (!Number.isFinite(pose.x) || !Number.isFinite(pose.y) || !Number.isFinite(pose.yaw) ||
      !Number.isFinite(pose.age_ms) || pose.age_ms < 0 || pose.age_ms > 1500) { return false; }
    const point = RoomMap.toImage(pose);
    return point.x >= 0 && point.x <= 1 && point.y >= 0 && point.y <= 1;
  }
}

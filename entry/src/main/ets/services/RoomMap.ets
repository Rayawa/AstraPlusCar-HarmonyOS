import { MapPoint, MapPose } from './PhoneApi';

/** Pixel calibration after cropping the original plan at (170, 265). The physical map frame is unchanged. */
export class RoomMap {
  static readonly id: string = '704sdi-final-v1';
  static readonly width: number = 1445;
  static readonly height: number = 1020;
  static readonly originX: number = 160;
  static readonly originY: number = 1014;
  static readonly pixelsPerMetre: number = 148;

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

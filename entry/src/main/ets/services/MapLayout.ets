import { MapPoint } from './PhoneApi';
import { RoomMap } from './RoomMap';

export enum LegendLayoutMode {
  Horizontal = 'horizontal',
  Vertical = 'vertical'
}

export enum HudLayoutMode {
  Card = 'card',
  Bar = 'bar'
}

export interface LayoutRect {
  left: number;
  top: number;
  width: number;
  height: number;
}

export interface OverlayMetrics {
  cardHudHeight: number;
  barHudHeight: number;
  horizLegendWidth: number;
  horizLegendHeight: number;
  vertLegendWidth: number;
  vertLegendHeight: number;
}

export interface MapLayoutResult {
  map: LayoutRect;
  hud: LayoutRect;
  legend: LayoutRect;
  legendMode: LegendLayoutMode;
  hudMode: HudLayoutMode;
  collisionFree: boolean;
}

interface OverlayCandidate {
  hud: LayoutRect;
  legend: LayoutRect;
  legendMode: LegendLayoutMode;
  hudMode: HudLayoutMode;
}

interface PlacementChoice {
  left: number;
  top: number;
  rawOverlap: number;
}

/**
 * Pure geometry solver for positioning and scaling the room map alongside
 * adaptive HUD and legend overlays without covering the interactive region.
 */
export class MapLayout {
  static readonly DEFAULT_METRICS: OverlayMetrics = {
    cardHudHeight: 114,
    barHudHeight: 82,
    horizLegendWidth: 296,
    horizLegendHeight: 32,
    vertLegendWidth: 108,
    vertLegendHeight: 124
  };

  private static readonly CARD_PAD: number = 8;
  private static readonly MAP_PAD: number = 4;
  private static readonly OVERLAY_GAP: number = 8;
  private static readonly SAFETY_MARGIN: number = 8;
  private static readonly MIN_MAP_WIDTH: number = 40;
  private static readonly SEARCH_ITERS: number = 16;

  private static cachedPolygon: MapPoint[] | null = null;

  private static activityPolygon(): MapPoint[] {
    if (MapLayout.cachedPolygon === null) {
      MapLayout.cachedPolygon = RoomMap.outer.map((point: MapPoint): MapPoint => RoomMap.toImage(point));
    }
    return MapLayout.cachedPolygon;
  }

  static empty(): MapLayoutResult {
    return {
      map: { left: 0, top: 0, width: 0, height: 0 },
      hud: { left: 0, top: 0, width: 0, height: 0 },
      legend: { left: 0, top: 0, width: 0, height: 0 },
      legendMode: LegendLayoutMode.Horizontal,
      hudMode: HudLayoutMode.Card,
      collisionFree: true
    };
  }

  static containsPoint(rect: LayoutRect, x: number, y: number): boolean {
    return rect.width > 0 && rect.height > 0 &&
      x >= rect.left && x <= rect.left + rect.width &&
      y >= rect.top && y <= rect.top + rect.height;
  }

  static rectsOverlap(a: LayoutRect, b: LayoutRect, gap: number = 0): boolean {
    const aRight = a.left + a.width;
    const aBottom = a.top + a.height;
    const bRight = b.left + b.width;
    const bBottom = b.top + b.height;
    return !(aRight + gap <= b.left || bRight + gap <= a.left ||
      aBottom + gap <= b.top || bBottom + gap <= a.top);
  }

  private static rectOverlapArea(a: LayoutRect, b: LayoutRect): number {
    const ox = Math.max(0, Math.min(a.left + a.width, b.left + b.width) - Math.max(a.left, b.left));
    const oy = Math.max(0, Math.min(a.top + a.height, b.top + b.height) - Math.max(a.top, b.top));
    return ox * oy;
  }

  private static pointInPolygon(u: number, v: number, poly: MapPoint[]): boolean {
    let inside = false;
    let j = poly.length - 1;
    for (let i = 0; i < poly.length; i++) {
      const a = poly[j];
      const b = poly[i];
      if ((a.y > v) !== (b.y > v) &&
        u < a.x + (v - a.y) * (b.x - a.x) / (b.y - a.y)) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  private static segmentIntersectsRect(
    p1: MapPoint,
    p2: MapPoint,
    rx1: number,
    ry1: number,
    rx2: number,
    ry2: number
  ): boolean {
    const dx = p2.x - p1.x;
    const dy = p2.y - p1.y;
    let t0 = 0;
    let t1 = 1;
    const ps: number[] = [-dx, dx, -dy, dy];
    const qs: number[] = [p1.x - rx1, rx2 - p1.x, p1.y - ry1, ry2 - p1.y];
    for (let i = 0; i < 4; i++) {
      const p = ps[i];
      const q = qs[i];
      if (p === 0) {
        if (q < 0) { return false; }
      } else {
        const t = q / p;
        if (p < 0) {
          if (t > t1) { return false; }
          if (t > t0) { t0 = t; }
        } else {
          if (t < t0) { return false; }
          if (t < t1) { t1 = t; }
        }
      }
    }
    return t0 <= t1;
  }

  static rectOverlapsActivity(rect: LayoutRect, mapRect: LayoutRect, margin: number = MapLayout.SAFETY_MARGIN): boolean {
    if (mapRect.width <= 0 || mapRect.height <= 0) { return true; }
    const rx1 = (rect.left - margin - mapRect.left) / mapRect.width;
    const ry1 = (rect.top - margin - mapRect.top) / mapRect.height;
    const rx2 = (rect.left + rect.width + margin - mapRect.left) / mapRect.width;
    const ry2 = (rect.top + rect.height + margin - mapRect.top) / mapRect.height;
    if (rx2 <= 0 || ry2 <= 0 || rx1 >= 1 || ry1 >= 1) { return false; }

    const poly = MapLayout.activityPolygon();
    for (let i = 0; i < poly.length; i++) {
      const pt = poly[i];
      if (pt.x >= rx1 && pt.x <= rx2 && pt.y >= ry1 && pt.y <= ry2) { return true; }
    }
    if (MapLayout.pointInPolygon(rx1, ry1, poly) ||
      MapLayout.pointInPolygon(rx2, ry1, poly) ||
      MapLayout.pointInPolygon(rx1, ry2, poly) ||
      MapLayout.pointInPolygon(rx2, ry2, poly)) {
      return true;
    }
    for (let i = 0; i < poly.length; i++) {
      const next = (i + 1) % poly.length;
      if (MapLayout.segmentIntersectsRect(poly[i], poly[next], rx1, ry1, rx2, ry2)) {
        return true;
      }
    }
    return false;
  }

  private static insideCard(rect: LayoutRect, cardWidth: number, cardHeight: number): boolean {
    return rect.width > 0 && rect.height > 0 &&
      rect.left >= 0 && rect.top >= 0 &&
      rect.left + rect.width <= cardWidth &&
      rect.top + rect.height <= cardHeight;
  }

  private static findBestPlacement(
    mw: number,
    aspect: number,
    cardWidth: number,
    cardHeight: number,
    candidate: OverlayCandidate
  ): PlacementChoice | null {
    const mapPad = MapLayout.MAP_PAD;
    const gap = MapLayout.OVERLAY_GAP;
    const maxW = Math.max(0, cardWidth - 2 * mapPad);
    const maxH = Math.max(0, cardHeight - 2 * mapPad);
    const mh = mw / aspect;
    if (mw > maxW + 0.01 || mh > maxH + 0.01) { return null; }

    const clampedW = Math.min(mw, maxW);
    const clampedH = Math.min(mh, maxH);
    const minX = mapPad;
    const maxX = cardWidth - mapPad - clampedW;
    const minY = mapPad;
    const maxY = cardHeight - mapPad - clampedH;

    const xs: number[] = [minX, (cardWidth - clampedW) / 2, maxX];
    if (candidate.legendMode === LegendLayoutMode.Vertical) {
      xs.push(candidate.legend.left - gap - clampedW);
    }

    const hudBottom = candidate.hud.top + candidate.hud.height;
    const legTop = candidate.legend.top;
    const ys: number[] = [(cardHeight - clampedH) / 2, minY, maxY];
    if (legTop > cardHeight / 2) {
      ys.push(legTop - gap - clampedH);
      ys.push((minY + legTop - gap - clampedH) / 2);
    }
    if (hudBottom < cardHeight / 2) {
      ys.push(hudBottom + gap);
      if (legTop > cardHeight / 2) {
        ys.push((hudBottom + gap + legTop - gap - clampedH) / 2);
      }
    }

    const idealX = (cardWidth - clampedW) / 2;
    const idealY = (cardHeight - clampedH) / 2;
    let best: PlacementChoice | null = null;
    let bestCost = Number.MAX_VALUE;

    for (let xi = 0; xi < xs.length; xi++) {
      const x = Math.max(minX, Math.min(maxX, xs[xi]));
      for (let yi = 0; yi < ys.length; yi++) {
        const y = Math.max(minY, Math.min(maxY, ys[yi]));
        const mapRect: LayoutRect = { left: x, top: y, width: clampedW, height: clampedH };
        if (!MapLayout.rectOverlapsActivity(candidate.hud, mapRect, MapLayout.SAFETY_MARGIN) &&
          !MapLayout.rectOverlapsActivity(candidate.legend, mapRect, MapLayout.SAFETY_MARGIN)) {
          const rawOverlap = MapLayout.rectOverlapArea(mapRect, candidate.hud) +
            MapLayout.rectOverlapArea(mapRect, candidate.legend);
          const cost = rawOverlap * 0.05 + Math.abs(x - idealX) + Math.abs(y - idealY);
          if (cost < bestCost) {
            bestCost = cost;
            best = { left: x, top: y, rawOverlap: rawOverlap };
          }
        }
      }
    }
    return best;
  }

  static solvePortrait(viewWidth: number, viewHeight: number): MapLayoutResult {
    if (!Number.isFinite(viewWidth) || !Number.isFinite(viewHeight) || viewWidth <= 0 || viewHeight <= 0) {
      return MapLayout.empty();
    }
    const aspect = RoomMap.width / RoomMap.height;
    const width = Math.min(viewWidth, viewHeight * aspect);
    const height = width / aspect;
    return {
      map: {
        left: (viewWidth - width) / 2,
        top: (viewHeight - height) / 2,
        width: width,
        height: height
      },
      hud: { left: 0, top: 0, width: 0, height: 0 },
      legend: { left: 0, top: 0, width: 0, height: 0 },
      legendMode: LegendLayoutMode.Horizontal,
      hudMode: HudLayoutMode.Card,
      collisionFree: true
    };
  }

  static solveLandscape(
    cardWidth: number,
    cardHeight: number,
    metrics: OverlayMetrics = MapLayout.DEFAULT_METRICS
  ): MapLayoutResult {
    if (!Number.isFinite(cardWidth) || !Number.isFinite(cardHeight) || cardWidth <= 0 || cardHeight <= 0) {
      return MapLayout.empty();
    }
    const pad = MapLayout.CARD_PAD;
    const mapPad = MapLayout.MAP_PAD;
    const gap = MapLayout.OVERLAY_GAP;
    const aspect = RoomMap.width / RoomMap.height;

    const availW = Math.max(40, cardWidth - 2 * pad);
    const hudW = Math.min(availW, Math.min(236, Math.max(188, cardWidth * 0.38)));
    const cardHudH = Math.max(60, metrics.cardHudHeight);
    const barHudH = Math.max(52, metrics.barHudHeight);

    const effHLegW = Math.min(metrics.horizLegendWidth, availW);
    const effHLegH = availW >= metrics.horizLegendWidth - 10 ?
      metrics.horizLegendHeight : Math.max(metrics.horizLegendHeight, 52);
    const effVLegW = Math.min(metrics.vertLegendWidth, availW);
    const effVLegH = metrics.vertLegendHeight;

    const candidates: OverlayCandidate[] = [
      // 1. Top-right card HUD + top-left horizontal legend
      {
        hud: { left: cardWidth - pad - hudW, top: pad, width: hudW, height: cardHudH },
        legend: { left: pad, top: pad, width: effHLegW, height: effHLegH },
        legendMode: LegendLayoutMode.Horizontal,
        hudMode: HudLayoutMode.Card
      },
      // 2. Top-right card HUD + bottom-left horizontal legend
      {
        hud: { left: cardWidth - pad - hudW, top: pad, width: hudW, height: cardHudH },
        legend: { left: pad, top: cardHeight - pad - effHLegH, width: effHLegW, height: effHLegH },
        legendMode: LegendLayoutMode.Horizontal,
        hudMode: HudLayoutMode.Card
      },
      // 3. Top-right card HUD + bottom-center horizontal legend
      {
        hud: { left: cardWidth - pad - hudW, top: pad, width: hudW, height: cardHudH },
        legend: { left: (cardWidth - effHLegW) / 2, top: cardHeight - pad - effHLegH, width: effHLegW, height: effHLegH },
        legendMode: LegendLayoutMode.Horizontal,
        hudMode: HudLayoutMode.Card
      },
      // 4. Top-right card HUD + bottom-right vertical legend
      {
        hud: { left: cardWidth - pad - hudW, top: pad, width: hudW, height: cardHudH },
        legend: { left: cardWidth - pad - effVLegW, top: cardHeight - pad - effVLegH, width: effVLegW, height: effVLegH },
        legendMode: LegendLayoutMode.Vertical,
        hudMode: HudLayoutMode.Card
      },
      // 5. Top full-width bar HUD + bottom-center horizontal legend
      {
        hud: { left: pad, top: pad, width: availW, height: barHudH },
        legend: { left: (cardWidth - effHLegW) / 2, top: cardHeight - pad - effHLegH, width: effHLegW, height: effHLegH },
        legendMode: LegendLayoutMode.Horizontal,
        hudMode: HudLayoutMode.Bar
      }
    ];

    const maxW = Math.max(0, cardWidth - 2 * mapPad);
    const maxH = Math.max(0, cardHeight - 2 * mapPad);
    const maxMw = Math.min(maxW, maxH * aspect);

    let bestResult: MapLayoutResult | null = null;
    let bestScore = -Number.MAX_VALUE;

    for (let i = 0; i < candidates.length; i++) {
      const candidate = candidates[i];
      if (!MapLayout.insideCard(candidate.hud, cardWidth, cardHeight) ||
        !MapLayout.insideCard(candidate.legend, cardWidth, cardHeight) ||
        MapLayout.rectsOverlap(candidate.hud, candidate.legend, gap)) {
        continue;
      }

      let chosenWidth = 0;
      let chosenPlacement: PlacementChoice | null = null;

      if (maxMw >= MapLayout.MIN_MAP_WIDTH) {
        const fullPlacement = MapLayout.findBestPlacement(maxMw, aspect, cardWidth, cardHeight, candidate);
        if (fullPlacement !== null) {
          chosenWidth = maxMw;
          chosenPlacement = fullPlacement;
        } else {
          let lo = MapLayout.MIN_MAP_WIDTH;
          let hi = maxMw;
          for (let step = 0; step < MapLayout.SEARCH_ITERS; step++) {
            const mid = (lo + hi) / 2;
            const placement = MapLayout.findBestPlacement(mid, aspect, cardWidth, cardHeight, candidate);
            if (placement !== null) {
              chosenWidth = mid;
              chosenPlacement = placement;
              lo = mid;
            } else {
              hi = mid;
            }
          }
        }
      }

      if (chosenPlacement !== null) {
        const score = chosenWidth * 100 - chosenPlacement.rawOverlap * 0.005 +
          (candidate.hudMode === HudLayoutMode.Card ? 5 : 0);
        if (score > bestScore) {
          bestScore = score;
          bestResult = {
            map: {
              left: chosenPlacement.left,
              top: chosenPlacement.top,
              width: chosenWidth,
              height: chosenWidth / aspect
            },
            hud: candidate.hud,
            legend: candidate.legend,
            legendMode: candidate.legendMode,
            hudMode: candidate.hudMode,
            collisionFree: true
          };
        }
      }
    }

    if (bestResult !== null) {
      return bestResult;
    }

    // Graceful fallback for very small floating windows.
    const fallbackW = Math.max(0, maxMw);
    const fallbackH = fallbackW / aspect;
    const clampedHudH = Math.min(cardHudH, Math.max(40, cardHeight - 2 * pad));
    const clampedLegH = Math.min(effHLegH, Math.max(24, cardHeight - 2 * pad));
    return {
      map: {
        left: (cardWidth - fallbackW) / 2,
        top: (cardHeight - fallbackH) / 2,
        width: fallbackW,
        height: fallbackH
      },
      hud: {
        left: Math.max(0, cardWidth - pad - hudW),
        top: Math.max(0, pad),
        width: Math.min(hudW, cardWidth),
        height: clampedHudH
      },
      legend: {
        left: Math.max(0, pad),
        top: Math.max(0, cardHeight - pad - clampedLegH),
        width: Math.min(effHLegW, cardWidth),
        height: clampedLegH
      },
      legendMode: LegendLayoutMode.Horizontal,
      hudMode: HudLayoutMode.Card,
      collisionFree: false
    };
  }
}

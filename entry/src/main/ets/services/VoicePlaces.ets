import { MapPoint } from './PhoneApi';
import catalog from './voice_places.json';

export interface VoicePlace {
  id: string;
  name: string;
  x: number;
  y: number;
  aliases: string[];
  description: string;
}

export class VoicePlaces {
  static readonly mapId: string = catalog.mapId;
  static readonly places: VoicePlace[] = catalog.places;

  static find(id: string): VoicePlace | undefined {
    return VoicePlaces.places.find((place: VoicePlace) => place.id === id);
  }

  static point(place: VoicePlace): MapPoint {
    return { x: place.x, y: place.y };
  }
}

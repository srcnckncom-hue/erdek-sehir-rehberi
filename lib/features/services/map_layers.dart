import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../nearby/points.dart';

/// Harita / Yakınımdakiler katmanlarının ikonu, rengi ve adı.
abstract final class MapLayerStyle {
  static AppIconData icon(MapLayer l) {
    final c = l.category;
    if (c != null) return CustomLayerIcons.icon(c.icon);
    return switch (l.name) {
      'pharmacy' => AppIcons.pharmacy,
      'business' => AppIcons.businesses,
      'taxi' => AppIcons.serviceTaxi,
      'atm' => AppIcons.serviceAtm,
      'parking' => AppIcons.bizCar,
      'wc' => AppIcons.amenityWc,
      'charging' => AppIcons.outage,
      'fuel' => AppIcons.serviceFuel,
      _ => AppIcons.places,
    };
  }

  static Color color(AppPalette p, MapLayer l) {
    final c = l.category;
    if (c != null) return c.color ?? p.iconBlue;
    return switch (l.name) {
      'pharmacy' => p.accentRed,
      'business' => p.iconOrange,
      'taxi' => p.iconOrange,
      'atm' => p.mint.foreground,
      'parking' => p.iconBlue,
      'wc' => p.aqua.foreground,
      'charging' => p.iconPurple,
      'fuel' => p.iconCrimson,
      _ => p.iconBlue,
    };
  }

  static String label(AppLocalizations l10n, MapLayer l) {
    final c = l.category;
    if (c != null) return c.label(l10n.localeName);
    return switch (l.name) {
      'pharmacy' => l10n.mapFilterPharmacy,
      'business' => l10n.mapFilterBusinesses,
      'taxi' => l10n.serviceTaxi,
      'atm' => l10n.serviceAtm,
      'parking' => l10n.serviceParking,
      'wc' => l10n.serviceWc,
      'charging' => l10n.serviceCharging,
      'fuel' => l10n.serviceFuel,
      _ => l10n.mapFilterPlaces,
    };
  }
}

/// Panelden eklenen katmanlar için seçilebilen simgeler. Anahtarlar panelde
/// (admin/lib/content/services_editor.dart) ve şemada (data/schemas/services.schema.json)
/// AYNI. iOS haritasında karşılığı olan SF Symbol adı da burada.
abstract final class CustomLayerIcons {
  static AppIconData icon(String key) => switch (key) {
        'health' => AppIcons.bizHealth,
        'pharmacy' => AppIcons.pharmacy,
        'money' => AppIcons.serviceAtm,
        'car' => AppIcons.bizCar,
        'fuel' => AppIcons.serviceFuel,
        'charging' => AppIcons.outage,
        'bus' => AppIcons.bus,
        'ferry' => AppIcons.ferry,
        'bike' => AppIcons.tripBike,
        'walk' => AppIcons.tripWalk,
        'wc' => AppIcons.amenityWc,
        'water' => AppIcons.water,
        'shower' => AppIcons.amenityShower,
        'food' => AppIcons.bizFood,
        'cafe' => AppIcons.bizCafe,
        'market' => AppIcons.bizMarket,
        'shop' => AppIcons.bizShopping,
        'hotel' => AppIcons.bizHotel,
        'beach' => AppIcons.placeBeach,
        'lifeguard' => AppIcons.amenityLifeguard,
        'nature' => AppIcons.placeNature,
        'historic' => AppIcons.placeHistoric,
        'viewpoint' => AppIcons.placeViewpoint,
        'fish' => AppIcons.fish,
        'mosque' => AppIcons.prayer,
        'phone' => AppIcons.contacts,
        'emergency' => AppIcons.emergency,
        'assembly' => AppIcons.assembly,
        'accessible' => AppIcons.amenityAccessible,
        'service' => AppIcons.bizService,
        'info' => AppIcons.info,
        'flag' => AppIcons.amenityFlag,
        _ => AppIcons.placeOther,
      };

  /// iOS Apple Haritalar iğnesindeki simge.
  static String sfSymbol(String key) => switch (key) {
        'health' => 'cross.fill',
        'pharmacy' => 'cross.case.fill',
        'money' => 'banknote.fill',
        'car' => 'car.fill',
        'fuel' => 'fuelpump.fill',
        'charging' => 'bolt.car.fill',
        'bus' => 'bus.fill',
        'ferry' => 'ferry.fill',
        'bike' => 'bicycle',
        'walk' => 'figure.walk',
        'wc' => 'toilet.fill',
        'water' => 'drop.fill',
        'shower' => 'shower.fill',
        'food' => 'fork.knife',
        'cafe' => 'cup.and.saucer.fill',
        'market' => 'cart.fill',
        'shop' => 'bag.fill',
        'hotel' => 'bed.double.fill',
        'beach' => 'beach.umbrella.fill',
        'lifeguard' => 'lifepreserver.fill',
        'nature' => 'tree.fill',
        'historic' => 'building.columns.fill',
        'viewpoint' => 'binoculars.fill',
        'fish' => 'fish.fill',
        'mosque' => 'moon.stars.fill',
        'phone' => 'phone.fill',
        'emergency' => 'staroflife.fill',
        'assembly' => 'person.3.fill',
        'accessible' => 'figure.roll',
        'service' => 'wrench.and.screwdriver.fill',
        'info' => 'info.circle.fill',
        'flag' => 'flag.fill',
        _ => 'mappin',
      };
}

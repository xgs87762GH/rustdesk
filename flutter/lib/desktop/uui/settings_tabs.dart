/// Desktop settings categories. Kept separate from the settings page so
/// navigation metadata and search can share it without circular imports.
enum SettingsTabKey {
  general,
  safety,
  network,
  display,
  account,
  printer,
  about,
}

/// Translation key for a settings category label.
String uuiSettingsTabLabelKey(SettingsTabKey key) {
  switch (key) {
    case SettingsTabKey.general:
      return 'General';
    case SettingsTabKey.safety:
      return 'Security';
    case SettingsTabKey.network:
      return 'Network';
    case SettingsTabKey.display:
      return 'Display';
    case SettingsTabKey.account:
      return 'Account';
    case SettingsTabKey.printer:
      return 'Printer';
    case SettingsTabKey.about:
      return 'About';
  }
}

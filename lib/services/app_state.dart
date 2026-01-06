enum AppState { idle, recording, sessionActive }

extension AppStateX on AppState {
  static AppState fromString(String s) {
    switch (s) {
      case 'RECORDING':
        return AppState.recording;
      case 'SESSION_ACTIVE':
        return AppState.sessionActive;
      default:
        return AppState.idle;
    }
  }
}


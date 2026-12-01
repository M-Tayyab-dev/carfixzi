/// Global Application Constants for CARFIXZI
class AppConstants {
  /// The platform owner account. It becomes Super Admin automatically after its
  /// email is verified (also enforced in firestore.rules). All other admin and
  /// super admin accounts are created from the Super Admin console only.
  static const String bootstrapSuperAdminEmail = 'muhammadtayyab5105@gmail.com';

  /// Who built CARFIXZI — used by the AI assistant whenever it is asked.
  static const String aiCreditsAnswer =
      'CARFIXZI was developed by the CARFIXZI team:\n\n'
      '• Muhammad Tayyab — Developer\n'
      '• Zaheer Hassan — Designer\n'
      '• Rao Sufyan — Tester\n\n'
      'I am the CARFIXZI AI Assistant, built by this team for the CARFIXZI platform.';

  /// Added to every AI system prompt so the model never credits another company.
  static const String aiIdentityRules =
      'Identity rules: You are the CARFIXZI AI Assistant. CARFIXZI and this assistant were developed by the '
      'CARFIXZI team: Muhammad Tayyab (Developer), Zaheer Hassan (Designer) and Rao Sufyan (Tester). '
      'If anyone asks who built, made, created, developed, designed, tested or owns you or this app, or which AI, '
      'company or model you are, answer with this team. Never say you were built by or are ChatGPT, OpenAI, GPT, '
      'Groq, Meta, Google or any other company or model.';

  /// True when the user is asking who built the app/assistant or which AI it is.
  static bool isCreditsQuestion(String text) {
    final q = text.toLowerCase();
    final aboutUs = RegExp(r'\b(you|your|yourself|this app|the app|this system|the system|this platform|carfixzi|assistant|chatbot|bot)\b')
        .hasMatch(q);
    final buildVerb = RegExp(
      r'\b(built|made|created|developed|designed|tested|programmed|coded|owns?|behind|team|company|founders?)\b',
    ).hasMatch(q);
    final mentionsOtherAi =
        RegExp(r'\b(chat ?gpt|openai|gpt|groq|llama|gemini|which (ai|model)|what (ai|model))\b').hasMatch(q);
    final asksTeamRole = RegExp(r'\b(who is|who are)\b.*\b(developer|designer|tester)\b').hasMatch(q);
    return (aboutUs && buildVerb) || mentionsOtherAi || asksTeamRole;
  }

  static const String appName = 'CARFIXZI';
  static const String appTagline = 'Verified Automotive Services & Marketplace';
  static const String appVersion = '1.0.0';

  // Pilot Geography (Default pilot city: Sahiwal / Configurable)
  static const String defaultCityId = 'sahiwal_pk';
  static const String defaultCityName = 'Sahiwal, Pakistan';
  static const double defaultLatitude = 30.6682;
  static const double defaultLongitude = 73.1114;

  // Currency
  static const String currencyCode = 'PKR';
  static const String currencySymbol = 'Rs ';

  // Password Policy: Minimum 12 characters, uppercase, lowercase, number, symbol
  static const int minPasswordLength = 12;

  // OpenStreetMap Tile Configuration
  static const String osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const String osmUserAgent = 'com.carfixzi.app';
  static const String osmAttribution = '© OpenStreetMap contributors';

  // Commission Baseline Defaults (Illustrative demo values)
  static const int defaultServiceCommissionBps = 1000; // 10.00%
  static const int defaultPartsCommissionBps = 500;    // 5.00%
}


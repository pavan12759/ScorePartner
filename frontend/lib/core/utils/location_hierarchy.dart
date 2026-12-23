/// Canonical hierarchical location (`district`, `state`, `country`) resolved from
/// explicit user profile fields and/or free-form `location` strings.
class LocationHierarchy {
  final String district;
  final String state;
  final String country;

  const LocationHierarchy({
    this.district = '',
    this.state = '',
    this.country = '',
  });

  bool get hasDistrict => district.isNotEmpty;
  bool get hasState => state.isNotEmpty;
  bool get hasCountry => country.isNotEmpty;
  bool get isEmpty => !hasDistrict && !hasState && !hasCountry;

  /// Compact badge/subtitle string such as `"Hyderabad, Telangana"`.
  String get shortLabel {
    if (hasDistrict && hasState) return '$district, $state';
    if (hasDistrict && hasCountry) return '$district, $country';
    if (hasDistrict) return district;
    if (hasState && hasCountry) return '$state, $country';
    if (hasState) return state;
    if (hasCountry) return country;
    return '';
  }

  /// Resolves hierarchical location from explicit fields first, falling back to
  /// parsing [location] (e.g. `"Mahabubnagar, Telangana, India"` or `"Hyderabad"`).
  static LocationHierarchy resolve({
    String location = '',
    String district = '',
    String state = '',
    String country = '',
  }) {
    var outDistrict = _cleanDistrict(district);
    var outState = normalizeState(state);
    var outCountry = normalizeCountry(country);

    if (outDistrict.isEmpty || outState.isEmpty || outCountry.isEmpty) {
      final parsed = parseLocationString(location);
      if (outDistrict.isEmpty) outDistrict = parsed.district;
      if (outState.isEmpty) outState = parsed.state;
      if (outCountry.isEmpty) outCountry = parsed.country;
    }

    // Backfill state/country when only city/district or state is present.
    if (outState.isEmpty && outDistrict.isNotEmpty) {
      final cityMatch = _indianCityLookup[_key(outDistrict)];
      if (cityMatch != null) {
        outDistrict = cityMatch.display;
        outState = cityMatch.state;
        if (outCountry.isEmpty) outCountry = 'India';
      }
    }

    if (outCountry.isEmpty && outState.isNotEmpty) {
      if (_indianStateLookup.containsKey(_key(outState))) {
        outCountry = 'India';
      }
    }

    return LocationHierarchy(
      district: outDistrict,
      state: outState,
      country: outCountry,
    );
  }

  /// Parses a free-form [location] string into district, state, and country.
  static LocationHierarchy parseLocationString(String location) {
    final trimmed = location.trim();
    if (trimmed.isEmpty) return const LocationHierarchy();

    final rawParts = trimmed
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty && !_postalCodeRegex.hasMatch(p))
        .toList();

    if (rawParts.isEmpty) return const LocationHierarchy();

    // Remove case-insensitive adjacent duplicates while keeping order.
    final parts = <String>[];
    for (final part in rawParts) {
      if (parts.isEmpty || _key(parts.last) != _key(part)) {
        parts.add(part);
      }
    }

    String country = '';
    String state = '';
    String district = '';

    // 1. Check trailing token for Country.
    final maybeCountry = _countryLookup[_key(parts.last)];
    if (maybeCountry != null) {
      country = maybeCountry;
      parts.removeLast();
    }

    if (parts.isEmpty) {
      return LocationHierarchy(country: country);
    }

    // 2. Check remaining trailing token for known State / UT.
    final maybeState = _indianStateLookup[_key(parts.last)];
    if (maybeState != null) {
      state = maybeState;
      if (country.isEmpty) country = 'India';
      parts.removeLast();
    } else if (parts.length >= 2) {
      // Check if last token is a known Indian city (e.g. "LBS Stadium, Hyderabad").
      final cityAsLast = _indianCityLookup[_key(parts.last)];
      if (cityAsLast != null) {
        district = cityAsLast.display;
        state = cityAsLast.state;
        if (country.isEmpty) country = 'India';
        parts.clear();
      } else {
        // Generic "District, State" or "Locality, District, State" outside lookup table.
        state = _titleCaseIfNeeded(parts.removeLast());
      }
    }

    // 3. Determine District from remaining tokens.
    if (district.isEmpty && parts.isNotEmpty) {
      if (parts.length == 1) {
        final single = parts.first;
        final cityMatch = _indianCityLookup[_key(single)];
        if (cityMatch != null) {
          district = cityMatch.display;
          if (state.isEmpty) state = cityMatch.state;
          if (country.isEmpty) country = 'India';
        } else {
          district = _cleanDistrict(single);
        }
      } else {
        // e.g. ["Kukatpally", "Hyderabad"] -> prefer city/district token ("Hyderabad").
        final lastCity = _indianCityLookup[_key(parts.last)];
        if (lastCity != null) {
          district = lastCity.display;
          if (state.isEmpty) state = lastCity.state;
          if (country.isEmpty) country = 'India';
        } else {
          district = _cleanDistrict(parts.last);
        }
      }
    }

    return LocationHierarchy(
      district: district,
      state: state,
      country: country,
    );
  }

  static String normalizeState(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '';
    return _indianStateLookup[_key(clean)] ?? _titleCaseIfNeeded(clean);
  }

  static String normalizeCountry(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '';
    return _countryLookup[_key(clean)] ?? _titleCaseIfNeeded(clean);
  }

  static bool matchesRegion(String value, String target) {
    return _key(value) == _key(target) && _key(value).isNotEmpty;
  }

  static String _cleanDistrict(String raw) {
    var clean = raw.trim();
    if (clean.isEmpty) return '';
    clean = clean.replaceFirst(_districtSuffixRegex, '').trim();
    final cityMatch = _indianCityLookup[_key(clean)];
    if (cityMatch != null) return cityMatch.display;
    return _titleCaseIfNeeded(clean);
  }

  static String _key(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String _titleCaseIfNeeded(String value) {
    if (value.isEmpty) return '';
    // Preserve mixed-case names as entered; only format all-lowercase inputs.
    if (value != value.toLowerCase()) return value;
    return value
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static final RegExp _postalCodeRegex = RegExp(r'^\d{4,6}$');
  static final RegExp _districtSuffixRegex =
      RegExp(r'\s+(district|dist\.?|dt\.?)$', caseSensitive: false);

  static const Map<String, String> _countryLookup = {
    'in': 'India',
    'ind': 'India',
    'india': 'India',
    'bharat': 'India',
    'ae': 'United Arab Emirates',
    'uae': 'United Arab Emirates',
    'united arab emirates': 'United Arab Emirates',
    'uk': 'United Kingdom',
    'england': 'United Kingdom',
    'united kingdom': 'United Kingdom',
    'great britain': 'United Kingdom',
    'us': 'United States',
    'usa': 'United States',
    'united states': 'United States',
    'united states of america': 'United States',
    'au': 'Australia',
    'aus': 'Australia',
    'australia': 'Australia',
    'pk': 'Pakistan',
    'pak': 'Pakistan',
    'pakistan': 'Pakistan',
    'lk': 'Sri Lanka',
    'sl': 'Sri Lanka',
    'sri lanka': 'Sri Lanka',
    'bd': 'Bangladesh',
    'ban': 'Bangladesh',
    'bangladesh': 'Bangladesh',
    'np': 'Nepal',
    'nep': 'Nepal',
    'nepal': 'Nepal',
    'nz': 'New Zealand',
    'new zealand': 'New Zealand',
    'za': 'South Africa',
    'sa': 'South Africa',
    'south africa': 'South Africa',
    'ca': 'Canada',
    'can': 'Canada',
    'canada': 'Canada',
    'sg': 'Singapore',
    'singapore': 'Singapore',
  };

  static const Map<String, String> _indianStateLookup = {
    'ap': 'Andhra Pradesh',
    'andhra pradesh': 'Andhra Pradesh',
    'ar': 'Arunachal Pradesh',
    'arunachal pradesh': 'Arunachal Pradesh',
    'as': 'Assam',
    'assam': 'Assam',
    'br': 'Bihar',
    'bihar': 'Bihar',
    'cg': 'Chhattisgarh',
    'ct': 'Chhattisgarh',
    'chhattisgarh': 'Chhattisgarh',
    'ga': 'Goa',
    'goa': 'Goa',
    'gj': 'Gujarat',
    'gujarat': 'Gujarat',
    'hr': 'Haryana',
    'haryana': 'Haryana',
    'hp': 'Himachal Pradesh',
    'himachal pradesh': 'Himachal Pradesh',
    'jh': 'Jharkhand',
    'jharkhand': 'Jharkhand',
    'ka': 'Karnataka',
    'karnataka': 'Karnataka',
    'kl': 'Kerala',
    'kerala': 'Kerala',
    'mp': 'Madhya Pradesh',
    'madhya pradesh': 'Madhya Pradesh',
    'mh': 'Maharashtra',
    'maharashtra': 'Maharashtra',
    'mn': 'Manipur',
    'manipur': 'Manipur',
    'ml': 'Meghalaya',
    'meghalaya': 'Meghalaya',
    'mz': 'Mizoram',
    'mizoram': 'Mizoram',
    'nl': 'Nagaland',
    'nagaland': 'Nagaland',
    'od': 'Odisha',
    'or': 'Odisha',
    'orissa': 'Odisha',
    'odisha': 'Odisha',
    'pb': 'Punjab',
    'punjab': 'Punjab',
    'rj': 'Rajasthan',
    'rajasthan': 'Rajasthan',
    'sk': 'Sikkim',
    'sikkim': 'Sikkim',
    'tn': 'Tamil Nadu',
    'tamil nadu': 'Tamil Nadu',
    'tamilnadu': 'Tamil Nadu',
    'ts': 'Telangana',
    'tg': 'Telangana',
    'telangana': 'Telangana',
    'tr': 'Tripura',
    'tripura': 'Tripura',
    'up': 'Uttar Pradesh',
    'uttar pradesh': 'Uttar Pradesh',
    'uk': 'Uttarakhand',
    'ut': 'Uttarakhand',
    'uttaranchal': 'Uttarakhand',
    'uttarakhand': 'Uttarakhand',
    'wb': 'West Bengal',
    'west bengal': 'West Bengal',
    // Union Territories
    'an': 'Andaman and Nicobar Islands',
    'andaman and nicobar islands': 'Andaman and Nicobar Islands',
    'ch': 'Chandigarh',
    'dn': 'Dadra and Nagar Haveli and Daman and Diu',
    'dadra and nagar haveli and daman and diu': 'Dadra and Nagar Haveli and Daman and Diu',
    'dl': 'Delhi',
    'nct of delhi': 'Delhi',
    'jk': 'Jammu and Kashmir',
    'j&k': 'Jammu and Kashmir',
    'jammu & kashmir': 'Jammu and Kashmir',
    'jammu and kashmir': 'Jammu and Kashmir',
    'la': 'Ladakh',
    'ladakh': 'Ladakh',
    'ld': 'Lakshadweep',
    'lakshadweep': 'Lakshadweep',
    'py': 'Puducherry',
    'pondicherry': 'Puducherry',
  };

  static const Map<String, ({String display, String state})> _indianCityLookup = {
    // Telangana
    'hyderabad': (display: 'Hyderabad', state: 'Telangana'),
    'secunderabad': (display: 'Hyderabad', state: 'Telangana'),
    'mahabubnagar': (display: 'Mahabubnagar', state: 'Telangana'),
    'warangal': (display: 'Warangal', state: 'Telangana'),
    'karimnagar': (display: 'Karimnagar', state: 'Telangana'),
    'nizamabad': (display: 'Nizamabad', state: 'Telangana'),
    'khammam': (display: 'Khammam', state: 'Telangana'),
    'nalgonda': (display: 'Nalgonda', state: 'Telangana'),
    'suryapet': (display: 'Suryapet', state: 'Telangana'),
    'siddipet': (display: 'Siddipet', state: 'Telangana'),
    'adilabad': (display: 'Adilabad', state: 'Telangana'),
    'mancherial': (display: 'Mancherial', state: 'Telangana'),
    'nirmal': (display: 'Nirmal', state: 'Telangana'),
    'rangareddy': (display: 'Rangareddy', state: 'Telangana'),
    'medchal': (display: 'Medchal', state: 'Telangana'),
    'sangareddy': (display: 'Sangareddy', state: 'Telangana'),
    'kamareddy': (display: 'Kamareddy', state: 'Telangana'),
    'jagtial': (display: 'Jagtial', state: 'Telangana'),
    'hanamkonda': (display: 'Hanamkonda', state: 'Telangana'),
    'vikarabad': (display: 'Vikarabad', state: 'Telangana'),
    // Andhra Pradesh
    'vijayawada': (display: 'Vijayawada', state: 'Andhra Pradesh'),
    'visakhapatnam': (display: 'Visakhapatnam', state: 'Andhra Pradesh'),
    'vizag': (display: 'Visakhapatnam', state: 'Andhra Pradesh'),
    'guntur': (display: 'Guntur', state: 'Andhra Pradesh'),
    'tirupati': (display: 'Tirupati', state: 'Andhra Pradesh'),
    'kurnool': (display: 'Kurnool', state: 'Andhra Pradesh'),
    'nellore': (display: 'Nellore', state: 'Andhra Pradesh'),
    'rajahmundry': (display: 'Rajahmundry', state: 'Andhra Pradesh'),
    'rajamahendravaram': (display: 'Rajahmundry', state: 'Andhra Pradesh'),
    'kakinada': (display: 'Kakinada', state: 'Andhra Pradesh'),
    'anantapur': (display: 'Anantapur', state: 'Andhra Pradesh'),
    'kadapa': (display: 'Kadapa', state: 'Andhra Pradesh'),
    'ongole': (display: 'Ongole', state: 'Andhra Pradesh'),
    'eluru': (display: 'Eluru', state: 'Andhra Pradesh'),
    'chittoor': (display: 'Chittoor', state: 'Andhra Pradesh'),
    'srikakulam': (display: 'Srikakulam', state: 'Andhra Pradesh'),
    'vizianagaram': (display: 'Vizianagaram', state: 'Andhra Pradesh'),
    // Karnataka
    'bengaluru': (display: 'Bengaluru', state: 'Karnataka'),
    'bangalore': (display: 'Bengaluru', state: 'Karnataka'),
    'mysuru': (display: 'Mysuru', state: 'Karnataka'),
    'mysore': (display: 'Mysuru', state: 'Karnataka'),
    'mangaluru': (display: 'Mangaluru', state: 'Karnataka'),
    'mangalore': (display: 'Mangaluru', state: 'Karnataka'),
    'hubballi': (display: 'Hubballi', state: 'Karnataka'),
    'hubli': (display: 'Hubballi', state: 'Karnataka'),
    'belagavi': (display: 'Belagavi', state: 'Karnataka'),
    'belgaum': (display: 'Belagavi', state: 'Karnataka'),
    'kalaburagi': (display: 'Kalaburagi', state: 'Karnataka'),
    'davanagere': (display: 'Davanagere', state: 'Karnataka'),
    'ballari': (display: 'Ballari', state: 'Karnataka'),
    'shivamogga': (display: 'Shivamogga', state: 'Karnataka'),
    'tumakuru': (display: 'Tumakuru', state: 'Karnataka'),
    // Maharashtra
    'mumbai': (display: 'Mumbai', state: 'Maharashtra'),
    'bombay': (display: 'Mumbai', state: 'Maharashtra'),
    'pune': (display: 'Pune', state: 'Maharashtra'),
    'nagpur': (display: 'Nagpur', state: 'Maharashtra'),
    'nashik': (display: 'Nashik', state: 'Maharashtra'),
    'thane': (display: 'Thane', state: 'Maharashtra'),
    'navi mumbai': (display: 'Navi Mumbai', state: 'Maharashtra'),
    'aurangabad': (display: 'Chhatrapati Sambhajinagar', state: 'Maharashtra'),
    'chhatrapati sambhajinagar': (display: 'Chhatrapati Sambhajinagar', state: 'Maharashtra'),
    'solapur': (display: 'Solapur', state: 'Maharashtra'),
    'kolhapur': (display: 'Kolhapur', state: 'Maharashtra'),
    'amravati': (display: 'Amravati', state: 'Maharashtra'),
    'nanded': (display: 'Nanded', state: 'Maharashtra'),
    // Tamil Nadu
    'chennai': (display: 'Chennai', state: 'Tamil Nadu'),
    'madras': (display: 'Chennai', state: 'Tamil Nadu'),
    'coimbatore': (display: 'Coimbatore', state: 'Tamil Nadu'),
    'madurai': (display: 'Madurai', state: 'Tamil Nadu'),
    'tiruchirappalli': (display: 'Tiruchirappalli', state: 'Tamil Nadu'),
    'trichy': (display: 'Tiruchirappalli', state: 'Tamil Nadu'),
    'salem': (display: 'Salem', state: 'Tamil Nadu'),
    'tirunelveli': (display: 'Tirunelveli', state: 'Tamil Nadu'),
    'erode': (display: 'Erode', state: 'Tamil Nadu'),
    'vellore': (display: 'Vellore', state: 'Tamil Nadu'),
    'thanjavur': (display: 'Thanjavur', state: 'Tamil Nadu'),
    'thoothukudi': (display: 'Thoothukudi', state: 'Tamil Nadu'),
    // Kerala
    'kochi': (display: 'Kochi', state: 'Kerala'),
    'cochin': (display: 'Kochi', state: 'Kerala'),
    'thiruvananthapuram': (display: 'Thiruvananthapuram', state: 'Kerala'),
    'trivandrum': (display: 'Thiruvananthapuram', state: 'Kerala'),
    'kozhikode': (display: 'Kozhikode', state: 'Kerala'),
    'calicut': (display: 'Kozhikode', state: 'Kerala'),
    'thrissur': (display: 'Thrissur', state: 'Kerala'),
    'kollam': (display: 'Kollam', state: 'Kerala'),
    'kannur': (display: 'Kannur', state: 'Kerala'),
    'kottayam': (display: 'Kottayam', state: 'Kerala'),
    'palakkad': (display: 'Palakkad', state: 'Kerala'),
    // Delhi NCR & North India
    'delhi': (display: 'New Delhi', state: 'Delhi'),
    'new delhi': (display: 'New Delhi', state: 'Delhi'),
    'noida': (display: 'Gautam Buddha Nagar', state: 'Uttar Pradesh'),
    'greater noida': (display: 'Gautam Buddha Nagar', state: 'Uttar Pradesh'),
    'ghaziabad': (display: 'Ghaziabad', state: 'Uttar Pradesh'),
    'lucknow': (display: 'Lucknow', state: 'Uttar Pradesh'),
    'kanpur': (display: 'Kanpur', state: 'Uttar Pradesh'),
    'varanasi': (display: 'Varanasi', state: 'Uttar Pradesh'),
    'agra': (display: 'Agra', state: 'Uttar Pradesh'),
    'prayagraj': (display: 'Prayagraj', state: 'Uttar Pradesh'),
    'allahabad': (display: 'Prayagraj', state: 'Uttar Pradesh'),
    'meerut': (display: 'Meerut', state: 'Uttar Pradesh'),
    'bareilly': (display: 'Bareilly', state: 'Uttar Pradesh'),
    'gorakhpur': (display: 'Gorakhpur', state: 'Uttar Pradesh'),
    'gurugram': (display: 'Gurugram', state: 'Haryana'),
    'gurgaon': (display: 'Gurugram', state: 'Haryana'),
    'faridabad': (display: 'Faridabad', state: 'Haryana'),
    'panipat': (display: 'Panipat', state: 'Haryana'),
    'rohtak': (display: 'Rohtak', state: 'Haryana'),
    'hisar': (display: 'Hisar', state: 'Haryana'),
    'karnal': (display: 'Karnal', state: 'Haryana'),
    'ambala': (display: 'Ambala', state: 'Haryana'),
    'chandigarh': (display: 'Chandigarh', state: 'Chandigarh'),
    'ludhiana': (display: 'Ludhiana', state: 'Punjab'),
    'amritsar': (display: 'Amritsar', state: 'Punjab'),
    'jalandhar': (display: 'Jalandhar', state: 'Punjab'),
    'patiala': (display: 'Patiala', state: 'Punjab'),
    'mohali': (display: 'Mohali', state: 'Punjab'),
    // West / Central / East / NE India
    'ahmedabad': (display: 'Ahmedabad', state: 'Gujarat'),
    'surat': (display: 'Surat', state: 'Gujarat'),
    'vadodara': (display: 'Vadodara', state: 'Gujarat'),
    'baroda': (display: 'Vadodara', state: 'Gujarat'),
    'rajkot': (display: 'Rajkot', state: 'Gujarat'),
    'gandhinagar': (display: 'Gandhinagar', state: 'Gujarat'),
    'bhavnagar': (display: 'Bhavnagar', state: 'Gujarat'),
    'jamnagar': (display: 'Jamnagar', state: 'Gujarat'),
    'jaipur': (display: 'Jaipur', state: 'Rajasthan'),
    'jodhpur': (display: 'Jodhpur', state: 'Rajasthan'),
    'udaipur': (display: 'Udaipur', state: 'Rajasthan'),
    'kota': (display: 'Kota', state: 'Rajasthan'),
    'bikaner': (display: 'Bikaner', state: 'Rajasthan'),
    'ajmer': (display: 'Ajmer', state: 'Rajasthan'),
    'kolkata': (display: 'Kolkata', state: 'West Bengal'),
    'calcutta': (display: 'Kolkata', state: 'West Bengal'),
    'howrah': (display: 'Howrah', state: 'West Bengal'),
    'siliguri': (display: 'Siliguri', state: 'West Bengal'),
    'durgapur': (display: 'Durgapur', state: 'West Bengal'),
    'asansol': (display: 'Asansol', state: 'West Bengal'),
    'patna': (display: 'Patna', state: 'Bihar'),
    'gaya': (display: 'Gaya', state: 'Bihar'),
    'muzaffarpur': (display: 'Muzaffarpur', state: 'Bihar'),
    'ranchi': (display: 'Ranchi', state: 'Jharkhand'),
    'jamshedpur': (display: 'East Singhbhum', state: 'Jharkhand'),
    'dhanbad': (display: 'Dhanbad', state: 'Jharkhand'),
    'bhopal': (display: 'Bhopal', state: 'Madhya Pradesh'),
    'indore': (display: 'Indore', state: 'Madhya Pradesh'),
    'gwalior': (display: 'Gwalior', state: 'Madhya Pradesh'),
    'jabalpur': (display: 'Jabalpur', state: 'Madhya Pradesh'),
    'ujjain': (display: 'Ujjain', state: 'Madhya Pradesh'),
    'raipur': (display: 'Raipur', state: 'Chhattisgarh'),
    'bilaspur': (display: 'Bilaspur', state: 'Chhattisgarh'),
    'durg': (display: 'Durg', state: 'Chhattisgarh'),
    'bhilai': (display: 'Durg', state: 'Chhattisgarh'),
    'bhubaneswar': (display: 'Khordha', state: 'Odisha'),
    'cuttack': (display: 'Cuttack', state: 'Odisha'),
    'rourkela': (display: 'Sundargarh', state: 'Odisha'),
    'puri': (display: 'Puri', state: 'Odisha'),
    'guwahati': (display: 'Kamrup Metropolitan', state: 'Assam'),
    'dibrugarh': (display: 'Dibrugarh', state: 'Assam'),
    'dehradun': (display: 'Dehradun', state: 'Uttarakhand'),
    'haridwar': (display: 'Haridwar', state: 'Uttarakhand'),
    'panaji': (display: 'North Goa', state: 'Goa'),
    'margao': (display: 'South Goa', state: 'Goa'),
    'shimla': (display: 'Shimla', state: 'Himachal Pradesh'),
    'srinagar': (display: 'Srinagar', state: 'Jammu and Kashmir'),
    'jammu': (display: 'Jammu', state: 'Jammu and Kashmir'),
    'puducherry': (display: 'Puducherry', state: 'Puducherry'),
  };
}

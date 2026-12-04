import 'package:flutter/material.dart';

class LanguageScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const LanguageScreen({super.key, this.onBack});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  String _selectedLang = 'English (US)';
  String _searchQuery = '';

  final List<String> _languages = [
    'English (US)',
    'Filipino (Tagalog)',
    'Bisaya (Cebuano)',
    'Ilocano',
    'Spanish',
    'French',
    'Mandarin Chinese',
    'Japanese',
    'Korean',
  ];

  List<String> get _filteredLanguages {
    return _languages
        .where((lang) => lang.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.onBack != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: GestureDetector(
              onTap: widget.onBack,
              child: Row(
                children: const [
                  Icon(Icons.arrow_back, size: 18, color: Color(0xFF172014)),
                  SizedBox(width: 6),
                  Text(
                    'Back to More',
                    style: TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172014),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Language Settings', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF172014))),
              const SizedBox(height: 12),
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: 'Search language...',
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _filteredLanguages.length,
            itemBuilder: (context, index) {
              final lang = _filteredLanguages[index];
              final isSelected = _selectedLang == lang;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () {
                    setState(() => _selectedLang = lang);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Language updated to $lang')),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF2A7C13) : const Color(0xFFD7DED3),
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          lang,
                          style: TextStyle(
                            fontFamily: 'Open Sans',
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            color: const Color(0xFF172014),
                          ),
                        ),
                        if (isSelected)
                          const Icon(Icons.check_circle, color: Color(0xFF2A7C13), size: 20),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

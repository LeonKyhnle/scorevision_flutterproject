import 'package:flutter/material.dart';
import 'package:scorevision_flutterproject/api/score_api.dart' as api;
import 'package:scorevision_flutterproject/screens/players_screen.dart' show Brand;

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _api = api.ScoreApi();
  bool _loading = true;

  List<api.PlayerEntry> _players = [];
  List<api.PlayerEntry> _shown = [];

  // Filter
  final _nameCtrl = TextEditingController();
  final _avgMinCtrl = TextEditingController();
  final _avgMaxCtrl = TextEditingController();
  DateTime? _from;
  DateTime? _to;

  // Neu: Sortierung & Infinite Scroll
  String _sortBy = 'average'; // 'name', 'average', 'date'
  bool _sortAsc = false;
  int _displayedCount = 20; // Starte mit 20 Einträgen
  final _scrollController = ScrollController();
  bool _isLoadingMore = false;

  // Neu: Tab-Filter
  String _timeFilter = 'all'; // 'today', 'week', 'month', 'all'

  @override
  void initState() {
    super.initState();
    _load();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _avgMinCtrl.dispose();
    _avgMaxCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _loadMore() {
    if (_isLoadingMore || _displayedCount >= _shown.length) return;

    setState(() => _isLoadingMore = true);

    // Simuliere kurze Ladepause
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _displayedCount = (_displayedCount + 20).clamp(0, _shown.length);
          _isLoadingMore = false;
        });
      }
    });
  }

  Future<void> _load() async {
    try {
      final data = await _api.fetchPlayers(); // List<api.PlayerEntry>
      _players = data;
      _apply();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fehler beim Laden: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _apply() {
    final q = _nameCtrl.text.trim().toLowerCase();
    final min = double.tryParse(_avgMinCtrl.text.trim());
    final max = double.tryParse(_avgMaxCtrl.text.trim());

    DateTime? parse(String s) => DateTime.tryParse(s);

    bool inRange(String iso) {
      final d = parse(iso);
      if (d == null) return true;
      if (_from != null && d.isBefore(DateTime(_from!.year, _from!.month, _from!.day))) {
        return false;
      }
      if (_to != null && d.isAfter(DateTime(_to!.year, _to!.month, _to!.day, 23, 59, 59))) {
        return false;
      }
      return true;
    }

    // Time filter
    bool inTimeFilter(String iso) {
      if (_timeFilter == 'all') return true;
      final d = parse(iso);
      if (d == null) return true;

      final now = DateTime.now();
      if (_timeFilter == 'today') {
        return d.year == now.year && d.month == now.month && d.day == now.day;
      } else if (_timeFilter == 'week') {
        final weekAgo = now.subtract(const Duration(days: 7));
        return d.isAfter(weekAgo);
      } else if (_timeFilter == 'month') {
        return d.year == now.year && d.month == now.month;
      }
      return true;
    }

    setState(() {
      _shown = _players.where((p) {
        final byName = q.isEmpty || p.name.toLowerCase().contains(q);
        final byMin = min == null || p.average >= min;
        final byMax = max == null || p.average <= max;
        final byDate = inRange(p.date);
        final byTime = inTimeFilter(p.date);
        return byName && byMin && byMax && byDate && byTime;
      }).toList();

      // Sortierung anwenden
      _sortList();

      // Reset display count
      _displayedCount = 20;
    });
  }

  void _sortList() {
    if (_sortBy == 'name') {
      _shown.sort((a, b) => _sortAsc
          ? a.name.compareTo(b.name)
          : b.name.compareTo(a.name));
    } else if (_sortBy == 'average') {
      _shown.sort((a, b) => _sortAsc
          ? a.average.compareTo(b.average)
          : b.average.compareTo(a.average));
    } else if (_sortBy == 'date') {
      _shown.sort((a, b) => _sortAsc
          ? a.date.compareTo(b.date)
          : b.date.compareTo(a.date));
    }
  }

  void _setSortBy(String field) {
    setState(() {
      if (_sortBy == field) {
        _sortAsc = !_sortAsc; // Toggle direction
      } else {
        _sortBy = field;
        _sortAsc = false; // Default: descending
      }
      _sortList();
    });
  }

  // Summary Stats berechnen
  double get _avgOfAll {
    if (_shown.isEmpty) return 0;
    return _shown.map((p) => p.average).reduce((a, b) => a + b) / _shown.length;
  }

  double get _bestAvg {
    if (_shown.isEmpty) return 0;
    return _shown.map((p) => p.average).reduce((a, b) => a > b ? a : b);
  }

  Future<void> _pickFrom() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _from ?? DateTime.now(),
    );
    if (d != null) {
      setState(() => _from = d);
      _apply();
    }
  }

  Future<void> _pickTo() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _to ?? DateTime.now(),
    );
    if (d != null) {
      setState(() => _to = d);
      _apply();
    }
  }

  String _fmtDateDMY(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  String _fmt(DateTime? d) =>
      d == null ? '—' : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  InputDecoration _inputDec(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: Brand.textMedium),
    filled: true,
    fillColor: Brand.cardBg,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Brand.border, width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Brand.primary, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;

    if (_loading) {
      return Scaffold(
        backgroundColor: Brand.bg,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Brand.bg,
      drawer: _buildNavigationDrawer(context, isSmallScreen),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: isSmallScreen ? 56 : 64,
        centerTitle: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: Icon(
              Icons.menu_rounded,
              color: Brand.textDark,
              size: isSmallScreen ? 22 : 26,
            ),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: isSmallScreen ? 60 : 80,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            Text(
              'ScoreVision',
              style: TextStyle(
                fontSize: isSmallScreen ? 20 : 26,
                fontWeight: FontWeight.w800,
                color: Brand.textDark,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ),
      body: Padding(
        padding: EdgeInsets.all(isSmallScreen ? 14 : 18),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
          decoration: BoxDecoration(
            color: Brand.cardBg,
            borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Text(
                'Statistiken',
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: isSmallScreen ? 20 : 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: isSmallScreen ? 12 : 16),

              // Filter Cards (einheitliches Design)
              Row(
                children: [
                  // Name Filter
                  Expanded(
                    flex: 3,
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Brand.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Brand.primary, width: 2),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search, color: Brand.primary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _nameCtrl,
                              onChanged: (_) => _apply(),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Brand.textDark,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Name suchen...',
                                hintStyle: TextStyle(color: Brand.textMedium),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Min Average
                  Expanded(
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Brand.secondary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Brand.secondary, width: 2),
                      ),
                      child: Center(
                        child: TextField(
                          controller: _avgMinCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _apply(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Brand.secondary,
                          ),
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            hintText: 'Min Ø',
                            hintStyle: TextStyle(
                              color: Brand.secondary.withOpacity(0.5),
                              fontWeight: FontWeight.w600,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Max Average
                  Expanded(
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Brand.accent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Brand.accent, width: 2),
                      ),
                      child: Center(
                        child: TextField(
                          controller: _avgMaxCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _apply(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Brand.accent,
                          ),
                          textAlign: TextAlign.center,
                          decoration: InputDecoration(
                            hintText: 'Max Ø',
                            hintStyle: TextStyle(
                              color: Brand.accent.withOpacity(0.5),
                              fontWeight: FontWeight.w600,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Clear Button
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Brand.textLight.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Brand.textLight, width: 2),
                    ),
                    child: IconButton(
                      onPressed: () {
                        _nameCtrl.clear();
                        _avgMinCtrl.clear();
                        _avgMaxCtrl.clear();
                        _from = null;
                        _to = null;
                        _apply();
                      },
                      icon: Icon(Icons.clear, color: Brand.textMedium),
                      tooltip: 'Filter zurücksetzen',
                    ),
                  ),
                ],
              ),

              SizedBox(height: isSmallScreen ? 12 : 16),

              // Tabs für Zeitfilter
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _TabButton(
                      label: 'Alle',
                      isActive: _timeFilter == 'all',
                      onTap: () => setState(() {
                        _timeFilter = 'all';
                        _apply();
                      }),
                    ),
                    const SizedBox(width: 8),
                    _TabButton(
                      label: 'Heute',
                      isActive: _timeFilter == 'today',
                      onTap: () => setState(() {
                        _timeFilter = 'today';
                        _apply();
                      }),
                    ),
                    const SizedBox(width: 8),
                    _TabButton(
                      label: 'Diese Woche',
                      isActive: _timeFilter == 'week',
                      onTap: () => setState(() {
                        _timeFilter = 'week';
                        _apply();
                      }),
                    ),
                    const SizedBox(width: 8),
                    _TabButton(
                      label: 'Dieser Monat',
                      isActive: _timeFilter == 'month',
                      onTap: () => setState(() {
                        _timeFilter = 'month';
                        _apply();
                      }),
                    ),
                  ],
                ),
              ),

              SizedBox(height: isSmallScreen ? 12 : 16),
              Divider(color: Brand.textLight, height: 1),
              SizedBox(height: isSmallScreen ? 12 : 16),

              // Player Cards (Liste, untereinander, Infinite Scroll)
              Expanded(
                child: _shown.isEmpty
                    ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.search_off, size: 48, color: Brand.textLight),
                      const SizedBox(height: 16),
                      Text(
                        'Keine Ergebnisse gefunden',
                        style: TextStyle(
                          color: Brand.textMedium,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
                    : ListView.separated(
                  controller: _scrollController,
                  itemCount: _displayedCount + (_isLoadingMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    // Loading Indicator am Ende
                    if (i == _displayedCount) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: CircularProgressIndicator(
                            color: Brand.primary,
                            strokeWidth: 2,
                          ),
                        ),
                      );
                    }

                    final p = _shown[i];
                    final isTop3 = i < 3;

                    Color cardColor;
                    if (i == 0) {
                      cardColor = const Color(0xFFFFD700); // Gold
                    } else if (i == 1) {
                      cardColor = const Color(0xFFC0C0C0); // Silber
                    } else if (i == 2) {
                      cardColor = const Color(0xFFCD7F32); // Bronze
                    } else {
                      cardColor = Brand.primary;
                    }

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardColor.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: cardColor.withOpacity(0.3),
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          // Rang Badge
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: cardColor,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  color: isTop3 ? Colors.black : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          // Name
                          Expanded(
                            child: Text(
                              p.name,
                              style: TextStyle(
                                color: Brand.textDark,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Average
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cardColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: cardColor,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Ø ',
                                  style: TextStyle(
                                    color: cardColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  p.average.toStringAsFixed(1),
                                  style: TextStyle(
                                    color: cardColor,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Datum
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 13,
                                color: Brand.textMedium,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _fmtDateDMY(p.date),
                                style: TextStyle(
                                  color: Brand.textMedium,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavigationDrawer(BuildContext context, bool isSmallScreen) {
    return Drawer(
      backgroundColor: Brand.cardBg,
      child: SafeArea(
        child: Column(
          children: [
            // Header mit Logo
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
              child: Column(
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: isSmallScreen ? 50 : 60,
                    fit: BoxFit.contain,
                  ),
                  SizedBox(height: isSmallScreen ? 8 : 12),
                  Text(
                    'ScoreVision',
                    style: TextStyle(
                      fontSize: isSmallScreen ? 18 : 20,
                      fontWeight: FontWeight.w800,
                      color: Brand.textDark,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Navigation Items
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.home_rounded,
                  color: Brand.primary,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Start',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/start');
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.secondary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Brand.secondary,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Neues Spiel',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/');
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  color: Brand.accent,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Statistiken',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
              },
            ),
            const Spacer(),

            // Footer
            Padding(
              padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
              child: Text(
                '© ScoreVision – v1.0',
                style: TextStyle(
                  color: Brand.textLight,
                  fontSize: isSmallScreen ? 10 : 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Summary Card
class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 2),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: Brand.textMedium,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// Tab Button
class _TabButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Brand.primary : Brand.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? Brand.primary : Brand.border,
            width: isActive ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.white : Brand.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

// Date Chip im Brand-Look
class _DateChip extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  const _DateChip({required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Brand.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Brand.border, width: 1.5),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: Brand.textDark,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              value,
              style: TextStyle(color: Brand.textMedium),
            ),
            const SizedBox(width: 4),
            Icon(Icons.calendar_today, size: 14, color: Brand.textMedium),
          ],
        ),
      ),
    );
  }
}

// Sortier-Button
class _SortButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final bool isAsc;
  final VoidCallback onTap;
  final bool centered;
  final bool alignRight;

  const _SortButton({
    required this.label,
    required this.isActive,
    required this.isAsc,
    required this.onTap,
    this.centered = false,
    this.alignRight = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          mainAxisAlignment: centered
              ? MainAxisAlignment.center
              : alignRight
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isActive ? Brand.primary : Brand.textMedium,
                fontSize: 14,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
            if (isActive) ...[
              const SizedBox(width: 4),
              Icon(
                isAsc ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14,
                color: Brand.primary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
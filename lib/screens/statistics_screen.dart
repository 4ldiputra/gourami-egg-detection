import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/database_service.dart';
import '../models/detection_result.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;

  // Data variables
  Map<String, int> _dailyStats = {};
  Map<String, int> _monthlyStats = {};
  int _totalEggs = 0;
  int _totalSessions = 0;
  double _averageEggsPerSession = 0.0;
  List<DetectionResult> _recentResults = [];
  String _bestDay = '';
  int _bestDayCount = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadStatistics();
  }

  Future<void> _loadStatistics() async {
    try {
      final sessions = await DatabaseService.instance.getAllSessions();
      final allResults = <DetectionResult>[];
      
      int totalEggs = 0;
      Map<String, int> dailyStats = {};
      Map<String, int> monthlyStats = {};

      for (String sessionId in sessions) {
        final results = await DatabaseService.instance.getResultsBySession(sessionId);
        allResults.addAll(results);
        
        for (var result in results) {
          totalEggs += result.eggCount;
          
          // Daily stats
          String dayKey = '${result.timestamp.day}/${result.timestamp.month}';
          dailyStats[dayKey] = (dailyStats[dayKey] ?? 0) + result.eggCount;
          
          // Monthly stats
          String monthKey = '${result.timestamp.month}/${result.timestamp.year}';
          monthlyStats[monthKey] = (monthlyStats[monthKey] ?? 0) + result.eggCount;
        }
      }

      // Find best day
      String bestDay = '';
      int bestDayCount = 0;
      dailyStats.forEach((day, count) {
        if (count > bestDayCount) {
          bestDayCount = count;
          bestDay = day;
        }
      });

      // Sort recent results
      allResults.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final recentResults = allResults.take(10).toList();

      setState(() {
        _dailyStats = dailyStats;
        _monthlyStats = monthlyStats;
        _totalEggs = totalEggs;
        _totalSessions = sessions.length;
        _averageEggsPerSession = sessions.isEmpty ? 0.0 : totalEggs / sessions.length;
        _recentResults = recentResults;
        _bestDay = bestDay;
        _bestDayCount = bestDayCount;
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading statistics: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistik'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Grafik'),
            Tab(text: 'Recent'),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadStatistics,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.teal))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildChartsTab(),
                _buildRecentTab(),
              ],
            ),
    );
  }

  Widget _buildOverviewTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary Cards
          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  'Total Telur',
                  '$_totalEggs',
                  Icons.egg,
                  Colors.orange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatCard(
                  'Total Sesi',
                  '$_totalSessions',
                  Icons.camera_alt,
                  Colors.blue,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _buildStatCard(
                  'Rata-rata',
                  '${_averageEggsPerSession.toStringAsFixed(1)}',
                  Icons.analytics,
                  Colors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildStatCard(
                  'Best Day',
                  '$_bestDayCount',
                  Icons.star,
                  Colors.purple,
                  subtitle: _bestDay,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Performance Metrics
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Performance Metrics',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  _buildMetricRow(
                    'Aktivitas Terakhir',
                    _recentResults.isNotEmpty 
                        ? _formatDateTime(_recentResults.first.timestamp)
                        : 'Tidak ada',
                    Icons.schedule,
                  ),
                  
                  const Divider(),
                  
                  _buildMetricRow(
                    'Sessions Hari Ini',
                    _getTodaySessions().toString(),
                    Icons.today,
                  ),
                  
                  const Divider(),
                  
                  _buildMetricRow(
                    'Telur Hari Ini',
                    _getTodayEggs().toString(),
                    Icons.egg_alt,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Quick Stats
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Quick Stats',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildQuickStat(
                        'Min/Session',
                        _getMinEggsPerSession().toString(),
                        Colors.red,
                      ),
                      _buildQuickStat(
                        'Max/Session',
                        _getMaxEggsPerSession().toString(),
                        Colors.green,
                      ),
                      _buildQuickStat(
                        'Median',
                        _getMedianEggsPerSession().toString(),
                        Colors.blue,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Daily Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Deteksi Harian (7 Hari Terakhir)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    child: _buildDailyChart(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Monthly Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Trend Bulanan',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    child: _buildMonthlyChart(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Distribution Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Distribusi Deteksi per Sesi',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    child: _buildDistributionChart(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentTab() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _recentResults.length,
      itemBuilder: (context, index) {
        final result = _recentResults[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.teal,
              child: Text(
                '${result.eggCount}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            title: Text('${result.eggCount} telur terdeteksi'),
            subtitle: Text(_formatDateTime(result.timestamp)),
            trailing: Icon(
              Icons.camera_alt,
              color: Colors.grey[600],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color, {
    String? subtitle,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[500],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricRow(String title, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.teal),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildDailyChart() {
    final spots = <FlSpot>[];
    final sortedDays = _dailyStats.keys.toList()
      ..sort((a, b) {
        final partsA = a.split('/');
        final partsB = b.split('/');
        final dateA = DateTime(2024, int.parse(partsA[1]), int.parse(partsA[0]));
        final dateB = DateTime(2024, int.parse(partsB[1]), int.parse(partsB[0]));
        return dateA.compareTo(dateB);
      });

    final recentDays = sortedDays.take(7).toList();
    
    for (int i = 0; i < recentDays.length; i++) {
      spots.add(FlSpot(i.toDouble(), _dailyStats[recentDays[i]]!.toDouble()));
    }

    if (spots.isEmpty) {
      return const Center(child: Text('Tidak ada data'));
    }

    return LineChart(
      LineChartData(
        gridData: FlGridData(show: true),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: true, reservedSize: 40),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index >= 0 && index < recentDays.length) {
                  return Text(recentDays[index], style: const TextStyle(fontSize: 10));
                }
                return const Text('');
              },
            ),
          ),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: true),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: Colors.teal,
            barWidth: 3,
            belowBarData: BarAreaData(
              show: true,
              color: Colors.teal.withOpacity(0.1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyChart() {
    final spots = <FlSpot>[];
    final sortedMonths = _monthlyStats.keys.toList()
      ..sort((a, b) {
        final partsA = a.split('/');
        final partsB = b.split('/');
        final dateA = DateTime(int.parse(partsA[1]), int.parse(partsA[0]));
        final dateB = DateTime(int.parse(partsB[1]), int.parse(partsB[0]));
        return dateA.compareTo(dateB);
      });

    for (int i = 0; i < sortedMonths.length; i++) {
      spots.add(FlSpot(i.toDouble(), _monthlyStats[sortedMonths[i]]!.toDouble()));
    }

    if (spots.isEmpty) {
      return const Center(child: Text('Tidak ada data'));
    }

    return BarChart(
      BarChartData(
        gridData: FlGridData(show: true),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(showTitles: true, reservedSize: 40),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index >= 0 && index < sortedMonths.length) {
                  return Text(sortedMonths[index], style: const TextStyle(fontSize: 10));
                }
                return const Text('');
              },
            ),
          ),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: true),
        barGroups: sortedMonths
            .asMap()
            .entries
            .map((entry) => BarChartGroupData(
                  x: entry.key,
                  barRods: [
                    BarChartRodData(
                      toY: _monthlyStats[entry.value]!.toDouble(),
                      color: Colors.teal,
                      width: 20,
                    ),
                  ],
                ))
            .toList(),
      ),
    );
  }

  Widget _buildDistributionChart() {
    final distribution = <String, int>{};
    
    for (var result in _recentResults) {
      final range = _getEggRange(result.eggCount);
      distribution[range] = (distribution[range] ?? 0) + 1;
    }

    if (distribution.isEmpty) {
      return const Center(child: Text('Tidak ada data'));
    }

    final sections = distribution.entries.map((entry) {
      final colors = [Colors.teal, Colors.orange, Colors.blue, Colors.red, Colors.green];
      final colorIndex = distribution.keys.toList().indexOf(entry.key);
      
      return PieChartSectionData(
        value: entry.value.toDouble(),
        title: '${entry.key}\n${entry.value}x',
        color: colors[colorIndex % colors.length],
        radius: 60,
        titleStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      );
    }).toList();

    return PieChart(
      PieChartData(
        sections: sections,
        sectionsSpace: 2,
        centerSpaceRadius: 40,
      ),
    );
  }

  String _getEggRange(int count) {
    if (count <= 10) return '1-10';
    if (count <= 20) return '11-20';
    if (count <= 50) return '21-50';
    if (count <= 100) return '51-100';
    return '100+';
  }

  int _getTodaySessions() {
    final today = DateTime.now();
    return _recentResults.where((result) {
      return result.timestamp.day == today.day &&
          result.timestamp.month == today.month &&
          result.timestamp.year == today.year;
    }).length;
  }

  int _getTodayEggs() {
    final today = DateTime.now();
    return _recentResults
        .where((result) {
          return result.timestamp.day == today.day &&
              result.timestamp.month == today.month &&
              result.timestamp.year == today.year;
        })
        .fold(0, (sum, result) => sum + result.eggCount);
  }

  int _getMinEggsPerSession() {
    if (_recentResults.isEmpty) return 0;
    return _recentResults.map((r) => r.eggCount).reduce((a, b) => a < b ? a : b);
  }

  int _getMaxEggsPerSession() {
    if (_recentResults.isEmpty) return 0;
    return _recentResults.map((r) => r.eggCount).reduce((a, b) => a > b ? a : b);
  }

  int _getMedianEggsPerSession() {
    if (_recentResults.isEmpty) return 0;
    final sorted = _recentResults.map((r) => r.eggCount).toList()..sort();
    return sorted[sorted.length ~/ 2];
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
}
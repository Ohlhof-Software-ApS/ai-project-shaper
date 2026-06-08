import 'dart:convert';
import 'package:ai_project_shaper/local_server/remote_control_client/client_models/local_api_responses.dart';
import 'package:ai_project_shaper/local_server/remote_control_client/data/local_server_data_source.dart';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'tabs/assistant_tab.dart';
import 'tabs/jobs_tab.dart';
import 'tabs/settings_tab.dart';

class MobileHomePage extends StatefulWidget {
  const MobileHomePage({super.key});

  @override
  State<MobileHomePage> createState() => _MobileHomePageState();
}

class _MobileHomePageState extends State<MobileHomePage> {
  int _currentIndex = 0;

  LocalServerDataSource? dataSource;
  WebSocketChannel? _wsChannel;
  List<RemoteJob> jobs = [];
  bool isConnected = false;

  void connectToServer(String ip) {
    if (ip.isEmpty) return;

    setState(() {
      dataSource = LocalServerDataSource(ipAddress: ip);
      isConnected = false;
    });

    _wsChannel?.sink.close();
    _wsChannel = dataSource!.streamJobs();

    _wsChannel!.stream.listen((data) {
      if (mounted) {
        setState(() {
          jobs = (jsonDecode(data) as List).map((j) => RemoteJob.fromJson(j)).toList();
          isConnected = true; // Stream active
        });
      }
    }, onError: (e) {
      setState(() => isConnected = false);
    }, onDone: () {
      setState(() => isConnected = false);
    });
  }

  @override
  void dispose() {
    _wsChannel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      AssistantTab(dataSource: dataSource, isConnected: isConnected),
      JobsTab(dataSource: dataSource, jobs: jobs),
      SettingsTab(dataSource: dataSource, isConnected: isConnected, onConnect: connectToServer),
    ];

    return Theme(
      data: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal, brightness: Brightness.dark),
        cardTheme: const CardThemeData(elevation: 4, margin: EdgeInsets.all(8)),
      ),
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('AI Shaper Remote'),
            actions: [
              Icon(
                isConnected ? Icons.cloud_done : Icons.cloud_off,
                color: isConnected ? Colors.greenAccent : Colors.redAccent,
              ),
              const SizedBox(width: 16),
            ],
          ),
          body: IndexedStack(
            index: _currentIndex,
            children: tabs,
          ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.chat), label: 'Assistant'),
              BottomNavigationBarItem(icon: Icon(Icons.list_alt), label: 'Jobs'),
              BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Workspace'),
            ],
          ),
        ),
      ),
    );
  }
}

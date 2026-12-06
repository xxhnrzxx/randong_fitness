// 调试用：一次性查看全部动作的起始/终点姿势
import 'package:flutter/material.dart';
import 'package:randong_fitness/gym_data.dart';
import 'package:randong_fitness/widgets/pose_view.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: GridView.count(
        crossAxisCount: 3,
        childAspectRatio: 1.5,
        children: [
          for (final e in kGymExercises)
            Card(
              child: Column(
                children: [
                  Text(e.name, style: const TextStyle(fontSize: 14)),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(child: PoseView(exercise: e, playing: false, staticT: 0, showLabel: false, height: 200)),
                        Expanded(child: PoseView(exercise: e, playing: false, staticT: 1, showLabel: false, height: 200)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  ),
);

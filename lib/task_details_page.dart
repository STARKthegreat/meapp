import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class TaskDetails extends StatelessWidget {
  final QueryDocumentSnapshot taskRef;
  const TaskDetails({super.key, required this.taskRef});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(taskRef['task']),
      ),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[SizedBox(height: 20)],
        ),
      ),
    );
  }
}

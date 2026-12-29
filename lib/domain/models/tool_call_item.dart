enum ToolCallStatus {
  proposed,
  confirmed,
  executed,
  undone,
  rejected,
}

class ToolCallRecord {
  final String id;
  final String toolName;
  final Map<String, dynamic> arguments;
  final ToolCallStatus status;
  final bool isDestructive;
  final bool requiresApproval;
  final String? resultMessage;
  final String? undoDescription;
  final DateTime timestamp;

  const ToolCallRecord({
    required this.id,
    required this.toolName,
    required this.arguments,
    this.status = ToolCallStatus.proposed,
    this.isDestructive = false,
    this.requiresApproval = false,
    this.resultMessage,
    this.undoDescription,
    required this.timestamp,
  });

  bool get canUndo => status == ToolCallStatus.executed && undoDescription != null;
  bool get needsConfirmation =>
      (isDestructive || requiresApproval) && status == ToolCallStatus.proposed;

  ToolCallRecord copyWith({
    String? id,
    String? toolName,
    Map<String, dynamic>? arguments,
    ToolCallStatus? status,
    bool? isDestructive,
    bool? requiresApproval,
    String? resultMessage,
    String? undoDescription,
    DateTime? timestamp,
  }) {
    return ToolCallRecord(
      id: id ?? this.id,
      toolName: toolName ?? this.toolName,
      arguments: arguments ?? this.arguments,
      status: status ?? this.status,
      isDestructive: isDestructive ?? this.isDestructive,
      requiresApproval: requiresApproval ?? this.requiresApproval,
      resultMessage: resultMessage ?? this.resultMessage,
      undoDescription: undoDescription ?? this.undoDescription,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'toolName': toolName,
      'arguments': arguments,
      'status': status.name,
      'isDestructive': isDestructive,
      'requiresApproval': requiresApproval,
      'resultMessage': resultMessage,
      'undoDescription': undoDescription,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory ToolCallRecord.fromJson(Map<String, dynamic> json) {
    return ToolCallRecord(
      id: json['id'] as String,
      toolName: json['toolName'] as String,
      arguments: Map<String, dynamic>.from(json['arguments'] as Map),
      status: ToolCallStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => ToolCallStatus.proposed,
      ),
      isDestructive: json['isDestructive'] as bool? ?? false,
      requiresApproval: json['requiresApproval'] as bool? ?? false,
      resultMessage: json['resultMessage'] as String?,
      undoDescription: json['undoDescription'] as String?,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

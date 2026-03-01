class CommentMarkersCount {
  final int todoCount;
  final int questionCount;
  final int planCount;

  const CommentMarkersCount({this.todoCount = 0, this.questionCount = 0, this.planCount = 0});

  CommentMarkersCount operator +(CommentMarkersCount other) => CommentMarkersCount(
        todoCount: todoCount + other.todoCount,
        questionCount: questionCount + other.questionCount,
        planCount: planCount + other.planCount,
      );
}

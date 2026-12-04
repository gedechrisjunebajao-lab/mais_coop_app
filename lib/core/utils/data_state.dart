sealed class DataState<T> {
  const DataState();
}

final class DataLoading<T> extends DataState<T> {
  const DataLoading();
}

final class DataSuccess<T> extends DataState<T> {
  final T data;

  const DataSuccess(this.data);
}

final class DataFailure<T> extends DataState<T> {
  final Object error;

  const DataFailure(this.error);
}

import 'dart:typed_data';

/// Cuts PCM that arrives in pieces of any size into chunks of [size] bytes.
class PcmChunker {
  PcmChunker(this.size) : _chunk = Uint8List(size);

  final int size;
  Uint8List _chunk;
  int _length = 0;

  /// The chunks that [bytes] completes.
  List<Uint8List> add(Uint8List bytes) {
    final chunks = <Uint8List>[];
    var from = 0;
    while (from < bytes.length) {
      final room = size - _length;
      final left = bytes.length - from;
      final taken = left < room ? left : room;
      _chunk.setRange(_length, _length + taken, bytes, from);
      _length += taken;
      from += taken;
      if (_length == size) chunks.add(_take());
    }
    return chunks;
  }

  /// The last chunk, filled up with silence. `null` when nothing is left.
  Uint8List? flush() => _length == 0 ? null : _take();

  Uint8List _take() {
    final chunk = _chunk;
    _chunk = Uint8List(size);
    _length = 0;
    return chunk;
  }
}

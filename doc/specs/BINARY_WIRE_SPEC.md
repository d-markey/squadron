# Binary Wire Protocol Specification

This specification defines the compact, endian-independent binary format for Squadron sidecar IPC.

## 1. General Principles
- **Endianness:** All multi-byte integers are encoded in **Little-Endian** byte order.
- **Variable Length Integers:** Unsigned integers are encoded as ULEB128. Signed integers are ZigZag encoded before ULEB128 encoding.
- **Framing:** Messages are length-prefixed (ULEB128).
- **Identity Preservation:** An `Identity Map` is maintained per connection.

## 2. Type Tags (1 byte)
| Tag | Type | Data Format |
| :--- | :--- | :--- |
| 0x01 | Null | None |
| 0x02 | Bool (True) | None |
| 0x03 | Bool (False) | None |
| 0x04 | Int | ZigZag ULEB128 |
| 0x05 | Double | 8-byte IEEE 754 (Little-Endian) |
| 0x06 | String | Length (ULEB128) + UTF-8 bytes |
| 0x07 | Map | Length (ULEB128) + N (Key, Value) pairs |
| 0x08 | Set | Length (ULEB128) + N items |
| 0x09 | List | Length (ULEB128) + N items |
| 0x0A | TypedData | Kind code (1 byte) + Length (ULEB128) + Raw bytes |
| 0xFF | Reference | ULEB128 (Pointer to previous instance index) |

## 3. Identity Mechanism
- **Registration:** Serialization of collections (List, Map, Set, TypedData) occurs via `SerializationContext`. Every time a collection or typed data buffer is encountered as a node in the serialization walk, it is assigned an incrementing index (0, 1, 2...) representing its sequence position in the stream.
- **Determinism:** To ensure the encoder and decoder maintain synchronized identity maps, traversal must be deterministic:
    - **Lists:** Serialized in index order (0 to N).
    - **Maps/Sets:** Serialized by iterating over elements in a stable, defined order (e.g., sorting keys for Maps).
- **Cycle/Shared Instance Safety:** If a collection or shared buffer is encountered again, a `Reference` (Tag 0xFF) is written with its previously assigned index, preventing recursion and maintaining graph integrity.
- **Deserialization:** The decoder maintains a `List<Object>` index. Upon encountering a collection or typed data instance, it is added to the list at the next index. If a `Reference` tag is read, the object is retrieved from the list at the specified index.

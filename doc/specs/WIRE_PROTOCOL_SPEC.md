# Wire Protocol Specification

This specification defines the framing and multiplexing envelope used for communication between the Squadron parent process and the sidecar worker process.

## 1. Framing
Every message sent over the `stdio` transport is framed using the following structure:
- **Total Length:** `ULEB128` (Unsigned LEB128) integer representing the length of the *Payload* in bytes.
- **Payload:** The encoded `Envelope`.

## 2. Envelope Structure
The Payload is a binary stream containing the following fields:
- **ChannelID:** `ULEB128` (Unique identifier for multiplexing multiple streams/requests over one pipe).
- **MessageType:** `1 byte` enumeration:
    - `0x00` (Request): Invocation of a service command.
    - `0x01` (Response): Result of a service command.
    - `0x02` (StreamItem): Data item for a stream.
    - `0x03` (ControlSignal): Internal protocol signals.
- **Data:** The binary data, encoded according to `BINARY_WIRE_SPEC.md`.

## 3. Control Signals (MessageType 0x03)
When `MessageType` is `0x03`, the first byte of the data identifies the specific signal:
- `0x01`: End of Stream
- `0x02`: Cancellation Requested
- `0x03`: Error (Followed by serialized Error object)
- `0x04`: Log Event

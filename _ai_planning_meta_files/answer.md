# Communication Options for Integration Driver

Given that you are currently using `Process.run` (which buffers output until the process terminates) and you want to receive messages **while** the driver is running (real-time), you have two primary options. 

### Recommendation: Local HTTP Server (Best Option)

The most robust way to get a "call" back to your main program while using `Process.run` is to establish an out-of-band communication channel. A temporary local HTTP server is ideal for this.

**Why it is best:**
*   **Works with `Process.run`:** Even though `Process.run` awaits completion, Dart's event loop continues to run, allowing your app to handle incoming HTTP requests concurrently.
*   **Clean Data:** You send structured JSON payloads (screenshot path, test name, etc.) instead of parsing noisy text logs.
*   **Decoupled:** It separates the "signal" (screenshot taken) from the "noise" (standard CLI output).

**Implementation Strategy:**

1.  **In AI Project Shaper (Main App):**
    *   Start an `HttpServer` on the loopback address (`InternetAddress.loopbackIPv4`) with an ephemeral port (`0`).
    *   Pass the assigned port to the integration driver via an environment variable when calling `Process.run`.

    ```dart
    // 1. Start Server
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) {
      // Handle message, e.g., read screenshot path
      print('Message received from driver');
      request.response.close();
    });

    // 2. Run Process with Port
    await Process.run(
      'flutter',
      ['drive', ...],
      environment: {'AI_SHAPER_CALLBACK_PORT': server.port.toString()},
    );
    
    await server.close();
    ```

2.  **In Integration Driver (External Project):**
    *   Read the port from `Platform.environment`.
    *   Send a POST request when `onScreenshot` fires.

    ```dart
    // In your integration_test_driver.dart
    final port = Platform.environment['AI_SHAPER_CALLBACK_PORT'];
    
    integrationDriver(
      onScreenshot: (String path) async {
        if (port != null) {
           final url = Uri.parse('http://127.0.0.1:$port/screenshot');
           final request = await HttpClient().postUrl(url);
           request.headers.add('content-type', 'application/json');
           request.write(jsonEncode({'path': path}));
           await request.close();
        }
        return true;
      },
    );
    ```

---

### Alternative: Standard Output (Requires `Process.start`)

If you prefer not to open network ports, you must switch from `Process.run` to `Process.start`. `Process.run` does not expose the output stream until the process finishes, so you would receive all screenshot notifications at the very end, which defeats the purpose.

**Implementation Strategy:**
1.  **Switch to `Process.start`:** This gives you a handle to the process immediately.
2.  **Listen to `stdout`:** Parse lines for a specific prefix string.
3.  **In Driver:** simply `print('AI_SHAPER_MSG:SCREENSHOT:/path/to/file')`.

```dart
final process = await Process.start('flutter', ['drive', ...]);
process.stdout
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .listen((line) {
      if (line.startsWith('AI_SHAPER_MSG:')) {
        // Handle message
      }
    });
```

**Verdict:** Use the **Local HTTP Server** approach if you want to keep `Process.run` or need structured data. Use **Process.start + Stdout** if you want to avoid networking code and just need a simple signal.
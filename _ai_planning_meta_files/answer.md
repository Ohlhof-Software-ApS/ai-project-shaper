To achieve this high-level "AI CMO" orchestration, you need to shift your system from a purely *reactive* execution model (doing exactly what is asked) to a *proactive* interpretive model (doing what is needed based on inferred intent). 

### Strategic Approach

1.  **The Assumption Layer (The CMO):** You need a distinct agent step that creates a "Context Object." Instead of a simple text prompt, this agent must output a structured object containing `{"facts": "...", "assumptions": "...", "strategy": "..."}`. The prompt for this agent must explicitly forbid asking clarifying questions and reward creative inference based on web search data.

2.  **The Translation Layer (Strategy to Spec):** Your strategy document is likely too abstract for code generation. You need an intermediate step that converts "we need a premium feel" into "use serif fonts, lots of whitespace, and a gold/black color palette." This ensures your existing coding agents receive concrete instructions.

3.  **The Multimodal Review Loop:** Your current review checks if code runs. The new review needs to check if the code "feels" right. You must implement a step that renders the code (using a headless browser like Puppeteer or Selenium), takes a screenshot, and feeds that image to a Vision-capable model (like GPT-4o or Claude 3.5 Sonnet) alongside the *original* user input. This closes the loop by checking if the visual result satisfies the vague original intent.

### Implementation Requests

Here are three detailed, single-line implementation requests to feed into your system to build these capabilities:

```text
```

```text
```

```text
```
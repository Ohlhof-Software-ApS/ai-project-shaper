To print the `window.dataLayer` object in the Chrome debug console, follow these steps:

1.  **Open Developer Tools**:
    *   Right-click anywhere on the webpage and select **Inspect**.
    *   Or use the keyboard shortcut:
        *   **Windows/Linux**: `Ctrl` + `Shift` + `J`
        *   **Mac**: `Cmd` + `Option` + `J`

2.  **Navigate to the Console Tab**: If you aren't already there, click the tab labeled **Console** at the top of the Developer Tools panel.

3.  **Enter the Command**: Type the following into the prompt and press **Enter**:
    ```javascript
    window.dataLayer
    ```
    *Alternatively, because `window` is the global object, you can usually just type:*
    ```javascript
    dataLayer
    ```

4.  **View the Output**: The console will return an array of objects. You can click the small arrow `>` next to the array to expand it and view the specific events and variables currently pushed to the data layer.

### Pro Tip:
If you want a cleaner view of the array, you can use:
```javascript
console.table(dataLayer)
```
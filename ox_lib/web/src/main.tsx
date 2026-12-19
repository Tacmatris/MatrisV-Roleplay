import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "@fontsource/rye/400.css";
import "@fontsource/im-fell-english/400.css";
import "@fontsource/im-fell-english/400-italic.css";
import "./index.css";
import App from "./App";
import { fas } from "@fortawesome/free-solid-svg-icons";
import { far } from "@fortawesome/free-regular-svg-icons";
import { fab } from "@fortawesome/free-brands-svg-icons";
import { library } from "@fortawesome/fontawesome-svg-core";
import { isEnvBrowser } from "./utils/misc";
import LocaleProvider from "./providers/LocaleProvider";
import ConfigProvider from "./providers/ConfigProvider";
import ErrorBoundary from "./providers/errorBoundary";

library.add(fas, far, fab);

if (isEnvBrowser()) {
  const root = document.getElementById("root");

  // browser preview only: a dusky backdrop instead of the game
  root!.style.background = "radial-gradient(ellipse at 50% 35%, #6b5a46 0%, #3b2f24 55%, #1d1610 100%)";
}

const root = document.getElementById("root");

createRoot(root!).render(
  <StrictMode>
    <LocaleProvider>
      <ConfigProvider>
        <ErrorBoundary>
          <App />
        </ErrorBoundary>
      </ConfigProvider>
    </LocaleProvider>
  </StrictMode>,
);

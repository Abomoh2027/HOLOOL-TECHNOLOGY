import type { ExpoConfig, ConfigContext } from "expo/config";

export default ({ config }: ConfigContext): ExpoConfig => {
  const easProjectId = process.env.EXPO_EAS_PROJECT_ID;
  return {
    ...config,
    name: "حُلول للتقنية",
    slug: "holool-technology",
    version: "1.0.0",
    orientation: "portrait",
    scheme: "holool",
    userInterfaceStyle: "dark",
    newArchEnabled: true,
    icon: "./assets/icon.png",
    splash: {
      image: "./assets/splash.png",
      resizeMode: "contain",
      backgroundColor: "#071A33"
    },
    ios: {
      supportsTablet: true,
      bundleIdentifier: "com.holool.technology"
    },
    android: {
      package: "com.holool.technology",
      versionCode: 1,
      supportsRTL: true,
      adaptiveIcon: {
        foregroundImage: "./assets/adaptive-icon.png",
        backgroundColor: "#071A33"
      },
      softwareKeyboardLayoutMode: "pan",
      permissions: [
        "android.permission.INTERNET",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.VIBRATE"
      ]
    },
    plugins: [
      "expo-router",
      [
        "expo-notifications",
        {
          icon: "./assets/notification-icon.png",
          color: "#18A8B5",
          defaultChannel: "default"
        }
      ],
      [
        "expo-splash-screen",
        {
          image: "./assets/splash.png",
          imageWidth: 188,
          resizeMode: "contain",
          backgroundColor: "#071A33"
        }
      ]
    ],
    experiments: {
      typedRoutes: false
    },
    extra: {
      eas: easProjectId ? { projectId: easProjectId } : undefined,
      supabaseUrl: process.env.EXPO_PUBLIC_SUPABASE_URL,
      supabasePublishableKey: process.env.EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY
    }
  };
};

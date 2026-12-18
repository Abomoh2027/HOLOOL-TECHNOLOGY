import React from "react";
import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { AuthProvider } from "../providers/auth-provider";
import { CartProvider } from "../providers/cart-provider";
import { C } from "../constants/theme";
import * as Notifications from "expo-notifications";

// Route-level error screen (expo-router picks this export up automatically).
export { AppErrorBoundary as ErrorBoundary } from "../components/AppError";

Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowBanner: true,
    shouldShowList: true,
    shouldPlaySound: true,
    shouldSetBadge: false
  })
});

export default function RootLayout() {
  return (
    <SafeAreaProvider>
      <AuthProvider>
        <CartProvider>
          <StatusBar style="light" />
          <Stack screenOptions={{
            headerShown: false,
            contentStyle: { backgroundColor: C.background },
            animation: "fade_from_bottom"
          }}>
            <Stack.Screen name="index" />
            <Stack.Screen name="(tabs)" />
            <Stack.Screen name="login" />
            <Stack.Screen name="quote" />
            <Stack.Screen name="contact" />
            <Stack.Screen name="support" />
            <Stack.Screen name="notifications" />
            <Stack.Screen name="assistant" />
            <Stack.Screen name="cart" />
            <Stack.Screen name="service/[id]" />
          </Stack>
        </CartProvider>
      </AuthProvider>
    </SafeAreaProvider>
  );
}

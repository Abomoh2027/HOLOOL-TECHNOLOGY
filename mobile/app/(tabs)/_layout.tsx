import React from "react";
import { Tabs } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../../constants/theme";
import { useCart } from "../../providers/cart-provider";

export default function TabLayout() {
  const { count } = useCart();
  return (
    <Tabs screenOptions={{
      headerShown: false,
      tabBarActiveTintColor: C.primary,
      tabBarInactiveTintColor: C.muted,
      tabBarStyle: {
        backgroundColor: C.backgroundSoft,
        borderTopColor: C.border,
        borderTopWidth: 1,
        height: 68,
        paddingTop: 8,
        paddingBottom: 8,
        elevation: 0
      },
      tabBarLabelStyle: { fontSize: 10, fontWeight: "700", marginTop: 1 }
    }}>
      <Tabs.Screen name="index" options={{
        title: "الرئيسية",
        tabBarIcon: ({ color, size, focused }) => <Ionicons name={focused ? "home" : "home-outline"} size={size} color={String(color)} />
      }} />
      <Tabs.Screen name="services" options={{
        title: "الخدمات",
        tabBarIcon: ({ color, size, focused }) => <Ionicons name={focused ? "layers" : "layers-outline"} size={size} color={String(color)} />
      }} />
      <Tabs.Screen name="store" options={{
        title: "المتجر",
        tabBarBadge: count > 0 ? (count > 9 ? "9+" : count) : undefined,
        tabBarBadgeStyle: { backgroundColor: C.primaryDeep, color: C.white, fontSize: 9 },
        tabBarIcon: ({ color, size, focused }) => <Ionicons name={focused ? "bag-handle" : "bag-handle-outline"} size={size} color={String(color)} />
      }} />
      <Tabs.Screen name="orders" options={{
        title: "طلباتي",
        tabBarIcon: ({ color, size, focused }) => <Ionicons name={focused ? "receipt" : "receipt-outline"} size={size} color={String(color)} />
      }} />
      <Tabs.Screen name="account" options={{
        title: "حسابي",
        tabBarIcon: ({ color, size, focused }) => <Ionicons name={focused ? "person" : "person-outline"} size={size} color={String(color)} />
      }} />
    </Tabs>
  );
}

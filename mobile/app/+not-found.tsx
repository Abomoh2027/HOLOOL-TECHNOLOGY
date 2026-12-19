import React from "react";
import { router } from "expo-router";
import { Button, EmptyState, Screen } from "../components/ui";

export default function NotFoundScreen() {
  return (
    <Screen>
      <EmptyState
        icon="compass-outline"
        title="الصفحة غير موجودة"
        subtitle="قد يكون الرابط غير صحيح أو أن الصفحة نُقلت."
        action={<Button title="العودة إلى الرئيسية" onPress={() => router.replace("/(tabs)")} />}
      />
    </Screen>
  );
}

import React from "react";
import { Text, View } from "react-native";
import { C } from "../constants/theme";
import { BrandMark, Button } from "./ui";

export function AppErrorBoundary({ error, retry }: { error: Error; retry: () => Promise<unknown> }) {
  return (
    <View style={{ flex: 1, backgroundColor: C.background, alignItems: "center", justifyContent: "center", padding: 28, gap: 14 }}>
      <BrandMark size={64} />
      <Text accessibilityRole="header" style={{ color: C.text, fontSize: 19, fontWeight: "900", textAlign: "center" }}>حدث خطأ غير متوقع</Text>
      <Text style={{ color: C.muted, fontSize: 12, lineHeight: 21, textAlign: "center" }}>
        تعذّر عرض هذه الشاشة. جرّب إعادة المحاولة، وإذا استمرت المشكلة فتواصل مع حُلول.
      </Text>
      {__DEV__ ? <Text style={{ color: C.danger, fontSize: 10, textAlign: "center" }}>{error.message}</Text> : null}
      <Button title="إعادة المحاولة" icon="refresh-outline" onPress={() => { retry(); }} />
    </View>
  );
}

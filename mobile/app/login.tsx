import React, { useState } from "react";
import { router } from "expo-router";
import { Linking, Pressable, Text, View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../constants/theme";
import { BrandMark, Button, Card, Field, Screen, TopBar } from "../components/ui";
import { useAuth } from "../providers/auth-provider";
import { readableError } from "../lib/api";
import { PRIVACY_URL } from "../lib/legal";

export default function LoginScreen() {
  const { signIn, signUp } = useAuth();
  const [mode, setMode] = useState<"login" | "signup">("login");
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");

  async function submit() {
    if (!email.trim() || password.length < 6 || (mode === "signup" && !name.trim())) {
      setError("أكمل البيانات المطلوبة. يجب أن تتكون كلمة المرور من 6 أحرف على الأقل.");
      return;
    }
    setBusy(true); setError(""); setNotice("");
    try {
      if (mode === "login") {
        await signIn(email, password);
        router.replace("/(tabs)/account");
      } else {
        const result = await signUp(email, password, name);
        if (result.needsEmailConfirmation) {
          setNotice("تم إنشاء الحساب. افتح بريدك الإلكتروني لتأكيد التسجيل ثم سجّل الدخول.");
          setMode("login");
        } else {
          router.replace("/(tabs)/account");
        }
      }
    } catch (e) {
      setError(readableError(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, justifyContent: "center", flexGrow: 1, gap: 18 }}>
      <TopBar title="حساب العميل" subtitle="دخول آمن إلى خدمات حُلول" back={() => router.back()} />
      <View style={{ alignItems: "center", gap: 11, marginVertical: 8 }}>
        <BrandMark size={76} />
        <Text style={{ color: C.text, fontSize: 23, fontWeight: "900" }}>مرحباً بك في حُلول</Text>
        <Text style={{ color: C.muted, fontSize: 12, textAlign: "center" }}>سجّل الدخول لمتابعة طلباتك وخدماتك وإشعاراتك.</Text>
      </View>
      <Card style={{ gap: 14 }}>
        <View style={{ flexDirection: "row-reverse", gap: 8 }}>
          {(["login", "signup"] as const).map((value) => (
            <Button key={value} title={value === "login" ? "تسجيل الدخول" : "حساب جديد"} variant={mode === value ? "primary" : "secondary"} onPress={() => { setMode(value); setError(""); setNotice(""); }} style={{ flex: 1 }} />
          ))}
        </View>
        {mode === "signup" ? <Field label="الاسم الكامل" value={name} onChangeText={setName} placeholder="الاسم كما تحب أن يظهر في حسابك" /> : null}
        <Field label="البريد الإلكتروني" value={email} onChangeText={setEmail} placeholder="name@example.com" keyboardType="email-address" autoCapitalize="none" autoCorrect={false} />
        <Field label="كلمة المرور" value={password} onChangeText={setPassword} placeholder="6 أحرف على الأقل" secureTextEntry />
        {error ? <Text style={{ color: C.danger, textAlign: "right", fontSize: 11 }}>{error}</Text> : null}
        {notice ? <Text style={{ color: C.success, textAlign: "right", fontSize: 11, lineHeight: 19 }}>{notice}</Text> : null}
        <Button title={mode === "login" ? "دخول إلى حسابي" : "إنشاء الحساب"} onPress={submit} loading={busy} icon="arrow-forward" />
      </Card>
      <View style={{ flexDirection: "row-reverse", alignItems: "center", justifyContent: "center", gap: 7 }}>
        <Ionicons name="shield-checkmark-outline" color={C.success} size={15} />
        <Text style={{ color: C.muted, fontSize: 10 }}>بياناتك محمية بسياسات الوصول في حسابك.</Text>
      </View>
      <Pressable accessibilityRole="link" onPress={() => Linking.openURL(PRIVACY_URL).catch(() => setError("تعذر فتح سياسة الخصوصية."))}>
        <Text style={{ color: C.primary, fontSize: 10, textAlign: "center", textDecorationLine: "underline" }}>بالمتابعة فأنت توافق على سياسة الخصوصية</Text>
      </Pressable>
    </Screen>
  );
}

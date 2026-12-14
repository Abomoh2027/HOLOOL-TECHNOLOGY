import React, { useState } from "react";
import { router } from "expo-router";
import { Text, View } from "react-native";
import { C } from "../constants/theme";
import { Button, Card, Field, Screen, TopBar } from "../components/ui";
import { createSupportTicket, readableError } from "../lib/api";
import { useAuth } from "../providers/auth-provider";

export default function SupportScreen() {
  const { user } = useAuth();
  const [subject, setSubject] = useState("");
  const [description, setDescription] = useState("");
  const [category, setCategory] = useState("technical");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  async function submit() {
    if (!subject.trim() || description.trim().length < 10) {
      setError("اكتب موضوعاً واضحاً ووصفاً لا يقل عن 10 أحرف.");
      return;
    }
    setBusy(true); setError(""); setSuccess("");
    try {
      const result = await createSupportTicket({ subject, description, category });
      setSuccess("تم إنشاء التذكرة رقم " + (result?.ticket?.ticket_number || "جديد") + ". سنقوم بمتابعتها.");
      setSubject(""); setDescription("");
    } catch (e) { setError(readableError(e)); }
    finally { setBusy(false); }
  }

  if (!user) {
    return (
      <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, gap: 16 }}>
        <TopBar title="الدعم الفني" subtitle="نساعدك على حل المشكلة" back={() => router.back()} />
        <Card style={{ alignItems: "center", gap: 12 }}>
          <Text style={{ color: C.text, textAlign: "center", fontSize: 15, fontWeight: "800" }}>يتطلب الدعم الفني تسجيل الدخول</Text>
          <Text style={{ color: C.muted, textAlign: "center", fontSize: 11 }}>سجّل الدخول حتى ترتبط التذكرة بحسابك وتتمكن من متابعتها.</Text>
          <Button title="تسجيل الدخول" onPress={() => router.push("/login")} />
        </Card>
      </Screen>
    );
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 30, gap: 15 }}>
      <TopBar title="تذكرة دعم فني" subtitle="أخبرنا عن المشكلة بالتفصيل" back={() => router.back()} />
      <Card style={{ gap: 12 }}>
        <Field label="موضوع التذكرة" value={subject} onChangeText={setSubject} placeholder="مثلاً: مشكلة في تسجيل الدخول" />
        <Text style={{ color: C.textSoft, fontSize: 11, textAlign: "right", fontWeight: "700" }}>تصنيف المشكلة</Text>
        <View style={{ flexDirection: "row-reverse", flexWrap: "wrap", gap: 7 }}>
          {[["technical", "تقنية"], ["account", "الحساب"], ["billing", "الفواتير"], ["other", "أخرى"]].map(([key, title]) => (
            <Button key={key} title={title} variant={category === key ? "primary" : "secondary"} onPress={() => setCategory(key)} style={{ flex: 1, minWidth: "42%" }} />
          ))}
        </View>
        <Field label="وصف المشكلة" value={description} onChangeText={setDescription} multiline placeholder="ما الذي حدث؟ ومتى بدأت المشكلة؟ وما الرسالة التي تظهر؟" />
        {error ? <Text style={{ color: C.danger, fontSize: 11, textAlign: "right" }}>{error}</Text> : null}
        {success ? <Text style={{ color: C.success, fontSize: 11, textAlign: "right", lineHeight: 18 }}>{success}</Text> : null}
        <Button title="إرسال التذكرة" onPress={submit} loading={busy} icon="paper-plane-outline" />
      </Card>
    </Screen>
  );
}

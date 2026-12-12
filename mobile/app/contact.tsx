import React, { useState } from "react";
import { router } from "expo-router";
import { Text, View } from "react-native";
import { C } from "../constants/theme";
import { Button, Card, Field, Screen, TopBar } from "../components/ui";
import { readableError, submitContactMessage } from "../lib/api";
import { useAuth } from "../providers/auth-provider";

export default function ContactScreen() {
  const { user, profile } = useAuth();
  const [name, setName] = useState(profile?.display_name || "");
  const [email, setEmail] = useState(user?.email || "");
  const [phone, setPhone] = useState(profile?.phone || "");
  const [subject, setSubject] = useState("");
  const [message, setMessage] = useState("");
  const [method, setMethod] = useState<"email" | "phone" | "whatsapp">("phone");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");

  async function submit() {
    if (!name.trim() || !subject.trim() || message.trim().length < 5 || (!email.trim() && !phone.trim())) {
      setError("أكمل الاسم والموضوع والرسالة، وأدخل البريد أو الهاتف على الأقل.");
      return;
    }
    setBusy(true); setError(""); setSuccess("");
    try {
      const result = await submitContactMessage({
        sender_name: name,
        email: email || undefined,
        phone: phone || undefined,
        subject,
        message,
        preferred_contact_method: method
      });
      setSuccess("وصلتنا رسالتك بنجاح. شكراً لتواصلك مع حُلول.");
      setSubject(""); setMessage("");
      return result;
    } catch (e) {
      setError(readableError(e));
    } finally { setBusy(false); }
  }

  return (
    <Screen scroll contentStyle={{ padding: 20, paddingTop: 13, paddingBottom: 35, gap: 15 }}>
      <TopBar title="تواصل معنا" subtitle="نحن هنا للإجابة عن استفساراتك" back={() => router.back()} />
      <Card style={{ gap: 12 }}>
        <Field label="الاسم" value={name} onChangeText={setName} placeholder="الاسم الكامل" />
        <Field label="البريد الإلكتروني" value={email} onChangeText={setEmail} placeholder="name@example.com" keyboardType="email-address" autoCapitalize="none" />
        <Field label="رقم الهاتف" value={phone} onChangeText={setPhone} placeholder="+967..." keyboardType="phone-pad" />
        <Field label="موضوع الرسالة" value={subject} onChangeText={setSubject} placeholder="كيف يمكننا مساعدتك؟" />
        <Text style={{ color: C.textSoft, fontSize: 11, textAlign: "right", fontWeight: "700" }}>طريقة التواصل المفضلة</Text>
        <View style={{ flexDirection: "row-reverse", gap: 7 }}>
          {[
            ["phone", "هاتف"], ["whatsapp", "واتساب"], ["email", "بريد"]
          ].map(([key, title]) => (
            <Button key={key} title={title} variant={method === key ? "primary" : "secondary"} onPress={() => setMethod(key as any)} style={{ flex: 1 }} />
          ))}
        </View>
        <Field label="رسالتك" value={message} onChangeText={setMessage} multiline placeholder="اكتب رسالتك هنا..." />
        {error ? <Text style={{ color: C.danger, fontSize: 11, textAlign: "right" }}>{error}</Text> : null}
        {success ? <Text style={{ color: C.success, fontSize: 11, textAlign: "right" }}>{success}</Text> : null}
        <Button title="إرسال الرسالة" onPress={submit} loading={busy} icon="send-outline" />
      </Card>
      <Card style={{ gap: 9 }}>
        <Text style={{ color: C.text, fontWeight: "800", textAlign: "right" }}>طرق أخرى للتواصل</Text>
        <Text style={{ color: C.muted, fontSize: 11, textAlign: "right" }}>يمكنك طلب معاودة الاتصال أو فتح تذكرة دعم من التطبيق.</Text>
        <Button title="فتح تذكرة دعم فني" variant="secondary" onPress={() => router.push("/support")} icon="headset-outline" />
      </Card>
    </Screen>
  );
}

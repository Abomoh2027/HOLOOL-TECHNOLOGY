import React, { useRef, useState } from "react";
import { KeyboardAvoidingView, Platform, ScrollView, Text, TextInput, View } from "react-native";
import { router } from "expo-router";
import { Ionicons } from "@expo/vector-icons";
import { C } from "../constants/theme";
import { Button, Card, ErrorBox, TopBar } from "../components/ui";
import { askAssistant, readableError } from "../lib/api";
import { useAuth } from "../providers/auth-provider";

type Message = { id: string; role: "user" | "assistant"; text: string };

export default function AssistantScreen() {
  const { user } = useAuth();
  const [messages, setMessages] = useState<Message[]>([
    { id: "welcome", role: "assistant", text: "مرحباً بك في مساعد حُلول الذكي. كيف يمكنني مساعدتك اليوم؟" }
  ]);
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const scrollRef = useRef<ScrollView | null>(null);

  async function send() {
    const prompt = input.trim();
    if (!prompt || busy) return;
    if (!user) {
      setError("للاستفادة من المساعد الذكي، يرجى تسجيل الدخول أولاً.");
      return;
    }
    const current: Message = { id: String(Date.now()), role: "user", text: prompt };
    setMessages((items) => [...items, current]);
    setInput(""); setBusy(true); setError("");
    try {
      const result = await askAssistant(prompt);
      setMessages((items) => [...items, {
        id: result.message_id || String(Date.now() + 1),
        role: "assistant",
        text: result.answer || "لم أتمكن من صياغة إجابة."
      }]);
    } catch (e) {
      setError(readableError(e));
    } finally {
      setBusy(false);
      setTimeout(() => scrollRef.current?.scrollToEnd({ animated: true }), 120);
    }
  }

  return (
    <KeyboardAvoidingView style={{ flex: 1, backgroundColor: C.background }} behavior={Platform.OS === "ios" ? "padding" : undefined}>
      <View style={{ flex: 1, paddingTop: 13, paddingHorizontal: 18 }}>
        <TopBar title="مساعد حُلول الذكي" subtitle="إجابات حول خدماتنا وحلولنا" back={() => router.back()} />
        <View style={{ flex: 1, marginBottom: 9 }}>
          <ScrollView ref={scrollRef} contentContainerStyle={{ gap: 10, paddingVertical: 9 }} showsVerticalScrollIndicator={false}>
            {messages.map((message) => (
              <View key={message.id} style={{ alignSelf: message.role === "user" ? "flex-start" : "flex-end", maxWidth: "90%" }}>
                <Card style={{
                  backgroundColor: message.role === "user" ? "#124963" : C.surface,
                  borderColor: message.role === "user" ? "#23718A" : C.border,
                  padding: 13,
                  gap: 5
                }}>
                  <Text style={{ color: C.text, textAlign: "right", fontSize: 12, lineHeight: 21 }}>{message.text}</Text>
                </Card>
              </View>
            ))}
            {busy ? <Text style={{ color: C.primary, textAlign: "right", fontSize: 10 }}>المساعد يكتب...</Text> : null}
          </ScrollView>
        </View>
        {error ? <ErrorBox message={error} /> : null}
        {!user ? <Button title="تسجيل الدخول لاستخدام المساعد" onPress={() => router.push("/login")} variant="secondary" /> : null}
        <View style={{ flexDirection: "row-reverse", alignItems: "center", gap: 8, paddingVertical: 12, borderTopColor: C.border, borderTopWidth: 1 }}>
          <TextInput
            value={input}
            onChangeText={setInput}
            placeholder="اكتب سؤالك..."
            placeholderTextColor={C.muted}
            editable={Boolean(user) && !busy}
            multiline
            textAlign="right"
            style={{ flex: 1, minHeight: 46, maxHeight: 100, borderRadius: 14, backgroundColor: C.surface, borderColor: C.border, borderWidth: 1, paddingHorizontal: 13, paddingVertical: 11, color: C.text, fontSize: 12 }}
          />
          <Button title="" icon="send" onPress={send} disabled={!input.trim() || busy || !user} style={{ width: 48, paddingHorizontal: 0 }} />
        </View>
        <Text style={{ color: C.muted, fontSize: 8, textAlign: "center", paddingBottom: 9 }}>قد يخطئ المساعد؛ تحقق من التفاصيل التجارية المهمة مع فريق حُلول.</Text>
      </View>
    </KeyboardAvoidingView>
  );
}

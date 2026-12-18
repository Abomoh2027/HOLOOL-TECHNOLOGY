import React from "react";
import {
  ActivityIndicator,
  Animated,
  DimensionValue,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TextInputProps,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { Ionicons } from "@expo/vector-icons";
import * as Haptics from "expo-haptics";
import { C, R } from "../constants/theme";

export function Screen({ children, scroll = false, contentStyle, edges = ["top"] }: {
  children: React.ReactNode;
  scroll?: boolean;
  contentStyle?: any;
  edges?: ("top" | "right" | "bottom" | "left")[];
}) {
  return (
    <SafeAreaView style={styles.safe} edges={edges}>
      {scroll ? (
        <ScrollView
          style={styles.flex}
          showsVerticalScrollIndicator={false}
          keyboardShouldPersistTaps="handled"
          contentContainerStyle={[styles.scrollContent, contentStyle]}
        >
          {children}
        </ScrollView>
      ) : (
        <View style={[styles.flex, contentStyle]}>{children}</View>
      )}
    </SafeAreaView>
  );
}

export function TopBar({ title, subtitle, right, back }: {
  title: string; subtitle?: string; right?: React.ReactNode; back?: () => void;
}) {
  return (
    <View style={styles.topBar}>
      <View style={styles.topText}>
        <Text style={styles.pageTitle}>{title}</Text>
        {subtitle ? <Text style={styles.pageSubtitle}>{subtitle}</Text> : null}
      </View>
      <View style={styles.topActions}>
        {back ? (
          <Pressable onPress={back} hitSlop={12} style={styles.iconButton} accessibilityRole="button" accessibilityLabel="رجوع">
            <Ionicons name="arrow-forward" size={20} color={C.text} />
          </Pressable>
        ) : null}
        {right}
      </View>
    </View>
  );
}

export function Card({ children, style, onPress }: {
  children: React.ReactNode; style?: any; onPress?: () => void;
}) {
  const content = <View style={[styles.card, style]}>{children}</View>;
  return onPress ? <Pressable accessibilityRole="button" onPress={onPress} style={({ pressed }) => pressed ? { opacity: 0.88 } : null}>{content}</Pressable> : content;
}

export function Button({ title, onPress, variant = "primary", loading = false, disabled = false, icon, style }: {
  title: string;
  onPress?: () => void;
  variant?: "primary" | "secondary" | "ghost" | "danger";
  loading?: boolean;
  disabled?: boolean;
  icon?: keyof typeof Ionicons.glyphMap;
  style?: any;
}) {
  const colors = variant === "primary"
    ? { backgroundColor: C.primary, color: C.background, borderColor: C.primary }
    : variant === "danger"
      ? { backgroundColor: "rgba(241,125,131,0.13)", color: C.danger, borderColor: "rgba(241,125,131,0.35)" }
      : variant === "secondary"
        ? { backgroundColor: C.surfaceRaised, color: C.text, borderColor: C.border }
        : { backgroundColor: "transparent", color: C.primary, borderColor: "transparent" };

  const handlePress = () => {
    // Light tactile feedback; never block the action if haptics are unavailable.
    try { Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {}); } catch {}
    onPress?.();
  };

  return (
    <Pressable
      onPress={handlePress}
      disabled={disabled || loading}
      accessibilityRole="button"
      accessibilityLabel={title}
      accessibilityState={{ disabled: disabled || loading, busy: loading }}
      android_ripple={{ color: "rgba(255,255,255,0.12)" }}
      style={({ pressed }) => [
        styles.button,
        { backgroundColor: colors.backgroundColor, borderColor: colors.borderColor },
        (disabled || loading) && styles.buttonDisabled,
        pressed && !disabled && { opacity: 0.86 },
        style
      ]}
    >
      {loading ? <ActivityIndicator size="small" color={colors.color} /> : null}
      {icon && !loading ? <Ionicons name={icon} size={18} color={colors.color} /> : null}
      <Text style={[styles.buttonText, { color: colors.color }]}>{title}</Text>
    </Pressable>
  );
}

export function IconButton({ icon, onPress, badge, accessibilityLabel }: {
  icon: keyof typeof Ionicons.glyphMap; onPress?: () => void; badge?: number; accessibilityLabel: string;
}) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} onPress={onPress} style={styles.iconButton}>
      <Ionicons name={icon} size={20} color={C.text} />
      {badge && badge > 0 ? <View style={styles.iconBadge}><Text style={styles.iconBadgeText}>{badge > 9 ? "9+" : badge}</Text></View> : null}
    </Pressable>
  );
}

export function Field({ label, hint, multiline, style, ...props }: TextInputProps & { label: string; hint?: string }) {
  return (
    <View style={styles.fieldWrap}>
      <Text style={styles.fieldLabel}>{label}</Text>
      <TextInput
        placeholderTextColor={C.muted}
        selectionColor={C.primary}
        textAlign="right"
        multiline={multiline}
        accessibilityLabel={label}
        style={[styles.input, multiline && styles.textArea, style]}
        {...props}
      />
      {hint ? <Text style={styles.fieldHint}>{hint}</Text> : null}
    </View>
  );
}

export function SectionTitle({ title, action, onAction, subtitle }: {
  title: string; action?: string; onAction?: () => void; subtitle?: string;
}) {
  return (
    <View style={styles.sectionTitle}>
      <View style={{ flex: 1 }}>
        <Text style={styles.sectionHeading}>{title}</Text>
        {subtitle ? <Text style={styles.sectionSub}>{subtitle}</Text> : null}
      </View>
      {action ? <Pressable onPress={onAction} accessibilityRole="button"><Text style={styles.sectionAction}>{action}</Text></Pressable> : null}
    </View>
  );
}

export function Pill({ children, tone = "default" }: { children: React.ReactNode; tone?: "default" | "success" | "warning" | "danger" }) {
  const color = tone === "success" ? C.success : tone === "warning" ? C.warning : tone === "danger" ? C.danger : C.primary;
  return <View style={[styles.pill, { borderColor: color + "66", backgroundColor: color + "16" }]}><Text style={[styles.pillText, { color }]}>{children}</Text></View>;
}

export function EmptyState({ icon = "file-tray-outline", title, subtitle, action }: {
  icon?: keyof typeof Ionicons.glyphMap; title: string; subtitle?: string; action?: React.ReactNode;
}) {
  return (
    <View style={styles.empty}>
      <View style={styles.emptyIcon}><Ionicons name={icon} size={27} color={C.primary} /></View>
      <Text style={styles.emptyTitle}>{title}</Text>
      {subtitle ? <Text style={styles.emptySubtitle}>{subtitle}</Text> : null}
      {action}
    </View>
  );
}

export function LoadingState({ label = "جارٍ التحميل..." }: { label?: string }) {
  return <View style={styles.loading} accessibilityRole="progressbar" accessibilityLabel={label}><ActivityIndicator color={C.primary} size="large" /><Text style={styles.loadingText}>{label}</Text></View>;
}

export function ErrorBox({ message, onRetry }: { message: string; onRetry?: () => void }) {
  return (
    <View style={styles.errorBox} accessibilityRole="alert" accessibilityLiveRegion="polite">
      <Ionicons name="alert-circle-outline" size={19} color={C.danger} />
      <Text style={styles.errorText}>{message}</Text>
      {onRetry ? <Pressable onPress={onRetry}><Text style={styles.retryText}>إعادة المحاولة</Text></Pressable> : null}
    </View>
  );
}

export function BrandMark({ size = 42 }: { size?: number }) {
  return (
    <View style={[styles.brandMark, { width: size, height: size, borderRadius: size * 0.29 }]}>
      <Text style={[styles.brandLetter, { fontSize: size * 0.52 }]}>ح</Text>
      <View style={[styles.brandDot, { width: size * 0.08, height: size * 0.08, right: size * 0.19, top: size * 0.17 }]} />
    </View>
  );
}

export function Skeleton({ height = 16, width = "100%", radius = 10, style }: {
  height?: number; width?: DimensionValue; radius?: number; style?: any;
}) {
  const opacity = React.useRef(new Animated.Value(0.45)).current;
  React.useEffect(() => {
    const loop = Animated.loop(Animated.sequence([
      Animated.timing(opacity, { toValue: 1, duration: 700, useNativeDriver: true }),
      Animated.timing(opacity, { toValue: 0.45, duration: 700, useNativeDriver: true })
    ]));
    loop.start();
    return () => loop.stop();
  }, [opacity]);
  return (
    <Animated.View
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={[{ height, width, borderRadius: radius, backgroundColor: C.surfaceRaised, opacity }, style]}
    />
  );
}

export function Row({ children, style }: { children: React.ReactNode; style?: any }) {
  return <View style={[styles.row, style]}>{children}</View>;
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: C.background },
  flex: { flex: 1 },
  scrollContent: { paddingHorizontal: 20, paddingTop: 10, paddingBottom: 36, gap: 18 },
  topBar: { flexDirection: "row-reverse", justifyContent: "space-between", alignItems: "center", marginBottom: 13, minHeight: 50, gap: 10 },
  topText: { flex: 1, gap: 3, alignItems: "flex-end" },
  pageTitle: { color: C.text, fontSize: 21, fontWeight: "800", textAlign: "right" },
  pageSubtitle: { color: C.muted, fontSize: 11, textAlign: "right" },
  topActions: { flexDirection: "row-reverse", alignItems: "center", gap: 8 },
  iconButton: { width: 42, height: 42, borderRadius: 15, backgroundColor: C.surface, borderWidth: 1, borderColor: C.border, alignItems: "center", justifyContent: "center" },
  iconBadge: { position: "absolute", top: -4, right: -4, minWidth: 17, height: 17, borderRadius: 9, backgroundColor: C.danger, alignItems: "center", justifyContent: "center", paddingHorizontal: 4 },
  iconBadgeText: { color: C.white, fontSize: 9, fontWeight: "800" },
  card: { backgroundColor: C.surface, borderColor: C.border, borderWidth: 1, borderRadius: R.lg, padding: 16, gap: 11 },
  button: { minHeight: 48, borderRadius: 15, borderWidth: 1, paddingHorizontal: 17, flexDirection: "row-reverse", alignItems: "center", justifyContent: "center", gap: 9 },
  buttonText: { fontSize: 13, fontWeight: "800" },
  buttonDisabled: { opacity: 0.5 },
  fieldWrap: { gap: 7, marginBottom: 5 },
  fieldLabel: { color: C.textSoft, fontSize: 12, fontWeight: "700", textAlign: "right" },
  input: { minHeight: 49, borderRadius: 13, borderWidth: 1, borderColor: C.border, backgroundColor: C.surface, color: C.text, paddingHorizontal: 14, fontSize: 13, textAlign: "right" },
  textArea: { minHeight: 110, paddingTop: 13, textAlignVertical: "top" },
  fieldHint: { fontSize: 10, color: C.muted, textAlign: "right" },
  sectionTitle: { flexDirection: "row-reverse", alignItems: "center", justifyContent: "space-between", gap: 8, marginBottom: 2 },
  sectionHeading: { color: C.text, fontSize: 16, fontWeight: "800", textAlign: "right" },
  sectionSub: { color: C.muted, fontSize: 10, marginTop: 4, textAlign: "right" },
  sectionAction: { color: C.primary, fontSize: 11, fontWeight: "700" },
  pill: { alignSelf: "flex-start", borderWidth: 1, borderRadius: 30, paddingHorizontal: 10, paddingVertical: 5 },
  pillText: { fontSize: 10, fontWeight: "700" },
  empty: { alignItems: "center", justifyContent: "center", gap: 9, paddingVertical: 40, paddingHorizontal: 22 },
  emptyIcon: { width: 58, height: 58, borderRadius: 21, backgroundColor: C.primarySoft, alignItems: "center", justifyContent: "center" },
  emptyTitle: { color: C.text, fontWeight: "800", fontSize: 14, textAlign: "center" },
  emptySubtitle: { color: C.muted, fontSize: 11, lineHeight: 19, textAlign: "center" },
  loading: { paddingVertical: 40, alignItems: "center", gap: 12 },
  loadingText: { color: C.muted, fontSize: 11 },
  errorBox: { flexDirection: "row-reverse", gap: 8, alignItems: "center", borderRadius: 13, backgroundColor: "rgba(241,125,131,0.1)", borderWidth: 1, borderColor: "rgba(241,125,131,0.25)", padding: 12 },
  errorText: { color: C.danger, fontSize: 11, flex: 1, textAlign: "right", lineHeight: 18 },
  retryText: { color: C.primary, fontSize: 11, fontWeight: "800" },
  brandMark: { alignItems: "center", justifyContent: "center", backgroundColor: C.primaryDeep, borderColor: C.primary, borderWidth: 1, overflow: "hidden" },
  brandLetter: { color: C.white, fontWeight: "900", marginTop: -4 },
  brandDot: { position: "absolute", borderRadius: 20, backgroundColor: C.white },
  row: { flexDirection: "row-reverse", alignItems: "center", gap: 10 }
});

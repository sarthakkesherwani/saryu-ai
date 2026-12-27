import AsyncStorage from '@react-native-async-storage/async-storage';
import { Feather } from '@expo/vector-icons';
import { StatusBar } from 'expo-status-bar';
import * as Clipboard from 'expo-clipboard';
import { LinearGradient } from 'expo-linear-gradient';
import Markdown from 'react-native-markdown-display';
import { WebView } from 'react-native-webview';
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import {
  ActivityIndicator,
  Animated,
  Image,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  type ScrollViewInstance,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { GlassButton, GlassSurface } from './src/Glass';
import {
  answer,
  ChatMessage,
  downloadModel,
  findInstalledModel,
  loadLocalModel,
  ModelProgress,
} from './src/model';

type Workspace = 'Study' | 'Code';
type StudyMode = 'Study' | 'Quiz' | 'Hints';
type Message = ChatMessage & { id: string };
type ModelState = 'checking' | 'missing' | 'downloading' | 'loading' | 'ready' | 'error';

const CHAT_KEY = 'saryu-mobile-chat-v1';
const starterPrompts = [
  { label: 'Explain a topic', prompt: 'Explain photosynthesis in simple words.' },
  { label: 'Quiz me', prompt: 'Quiz me on the solar system, one question at a time.' },
  { label: 'Give me a hint', prompt: 'Give me one hint for solving 5x − 4 = 21.' },
];

function extractHtml(text: string): string | null {
  const fenced = text.match(/```(?:html|htm)\s*\n([\s\S]*?)```/i)?.[1];
  const candidate = fenced ?? (/<(?:!doctype html|html|body)\b/i.test(text) ? text : null);
  if (!candidate || !/<(?:!doctype html|html|body)\b/i.test(candidate)) return null;
  return candidate.trim();
}

function formatBytes(bytes: number): string {
  return `${(bytes / 1_000_000_000).toFixed(1)} GB`;
}

function AppContent() {
  const [workspace, setWorkspace] = useState<Workspace>('Study');
  const [studyMode, setStudyMode] = useState<StudyMode>('Study');
  const [studyMessages, setStudyMessages] = useState<Message[]>([]);
  const [codeMessages, setCodeMessages] = useState<Message[]>([]);
  const messages = workspace === 'Study' ? studyMessages : codeMessages;
  const setMessages = workspace === 'Study' ? setStudyMessages : setCodeMessages;
  const [draft, setDraft] = useState('');
  const [modelState, setModelState] = useState<ModelState>('checking');
  const [downloadProgress, setDownloadProgress] = useState<ModelProgress | null>(null);
  const [errorMessage, setErrorMessage] = useState('');
  const [previewHtml, setPreviewHtml] = useState<string | null>(null);
  const [codePane, setCodePane] = useState<'Chat' | 'Preview'>('Chat');
  const [busy, setBusy] = useState(false);
  const scrollRef = useRef<ScrollViewInstance | null>(null);
  const llamaRef = useRef<Awaited<ReturnType<typeof loadLocalModel>> | null>(null);
  const animate = useRef(new Animated.Value(0)).current;

  useEffect(() => {
    let active = true;
    void (async () => {
      try {
        const [installed, rawStudy, rawCode] = await Promise.all([
          findInstalledModel(),
          AsyncStorage.getItem(`${CHAT_KEY}-study`),
          AsyncStorage.getItem(`${CHAT_KEY}-code`),
        ]);
        if (!active) return;
        setModelState(installed ? 'ready' : 'missing');
        const restore = (raw: string | null, update: (items: Message[]) => void) => {
          if (!raw) return;
          try {
            const restored = JSON.parse(raw) as Message[];
            if (Array.isArray(restored)) update(restored.slice(-40));
          } catch { /* Ignore an incomplete saved conversation. */ }
        };
        restore(rawStudy, setStudyMessages);
        restore(rawCode, setCodeMessages);
      } catch {
        if (active) setModelState('missing');
      }
    })();
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    const loop = Animated.loop(
      Animated.sequence([
        Animated.timing(animate, { toValue: 1, duration: 2600, useNativeDriver: true }),
        Animated.timing(animate, { toValue: 0, duration: 2600, useNativeDriver: true }),
      ]),
    );
    loop.start();
    return () => loop.stop();
  }, [animate]);

  useEffect(() => {
    if (messages.length) requestAnimationFrame(() => scrollRef.current?.scrollToEnd({ animated: true }));
  }, [messages]);

  const currentMode: StudyMode | 'Code' = workspace === 'Code' ? 'Code' : studyMode;
  const progressPercent = downloadProgress?.percent ?? 0;
  const heroShift = animate.interpolate({ inputRange: [0, 1], outputRange: [0, -4] });

  const saveChat = useCallback(async (next: Message[]) => {
    try {
      await AsyncStorage.setItem(`${CHAT_KEY}-${workspace.toLowerCase()}`, JSON.stringify(next.slice(-40)));
    } catch {
      // A full phone should not block a local answer.
    }
  }, [workspace]);

  const startDownload = useCallback(async () => {
    setErrorMessage('');
    setDownloadProgress(null);
    setModelState('downloading');
    try {
      await downloadModel(setDownloadProgress);
      setModelState('ready');
    } catch (error) {
      setErrorMessage(error instanceof Error ? error.message : 'Model download failed. Try again.');
      setModelState('error');
    }
  }, []);

  const clearChat = useCallback(async () => {
    setMessages([]);
    setPreviewHtml(null);
    setCodePane('Chat');
    await AsyncStorage.removeItem(`${CHAT_KEY}-${workspace.toLowerCase()}`);
  }, [setMessages, workspace]);

  const send = useCallback(
    async (value?: string, modeOverride?: StudyMode | 'Code') => {
      const prompt = (value ?? draft).trim();
      if (!prompt || busy) return;
      if (modelState !== 'ready') {
        setDraft(prompt);
        return;
      }
      setDraft('');
      setErrorMessage('');
      setBusy(true);
      const userMessage: Message = { id: `u-${Date.now()}`, role: 'user', content: prompt };
      const assistantId = `a-${Date.now()}`;
      const pendingAssistant: Message = { id: assistantId, role: 'assistant', content: '' };
      const before = messages;
      const history = [...before, userMessage];
      setMessages([...history, pendingAssistant]);
      let fullText = '';
      let streamTimer: ReturnType<typeof setTimeout> | undefined;

      try {
        if (!llamaRef.current) {
          setModelState('loading');
          llamaRef.current = await loadLocalModel();
          setModelState('ready');
        }
        const result = await answer(llamaRef.current, history, modeOverride ?? currentMode, (token) => {
          fullText += token;
          if (!streamTimer) {
            streamTimer = setTimeout(() => {
              streamTimer = undefined;
              const currentText = fullText;
              setMessages((items) =>
                items.map((item) => (item.id === assistantId ? { ...item, content: currentText } : item)),
              );
            }, 55);
          }
        });
        if (streamTimer) clearTimeout(streamTimer);
        const finalText = result || fullText || 'I could not make a reply. Please try again.';
        const completed = [...history, { ...pendingAssistant, content: finalText }];
        setMessages(completed);
        await saveChat(completed);
        const html = extractHtml(finalText);
        if (html) {
          setPreviewHtml(html);
          if (currentMode === 'Code') setCodePane('Preview');
        }
      } catch (error) {
        if (streamTimer) clearTimeout(streamTimer);
        const message = error instanceof Error ? error.message : 'Something interrupted the reply.';
        setErrorMessage(message);
        const failed = [
          ...history,
          { ...pendingAssistant, content: 'I ran into a problem while preparing that answer. Try once more.' },
        ];
        setMessages(failed);
        if (!llamaRef.current) setModelState('ready');
      } finally {
        setBusy(false);
      }
    }, [busy, currentMode, draft, messages, modelState, saveChat, setMessages],
  );

  const latestHtml = useMemo(() => {
    for (let index = messages.length - 1; index >= 0; index -= 1) {
      if (messages[index].role === 'assistant') {
        const found = extractHtml(messages[index].content);
        if (found) return found;
      }
    }
    return null;
  }, [messages]);

  const openPreview = useCallback((selectedHtml?: string) => {
    const html = selectedHtml ?? latestHtml ?? previewHtml;
    if (!html) return;
    setPreviewHtml(html);
    setWorkspace('Code');
    setCodePane('Preview');
  }, [latestHtml, previewHtml]);

  const selectWorkspace = (next: Workspace) => {
    setWorkspace(next);
    if (next === 'Code') setStudyMode('Study');
  };

  const copyLatest = async (text: string) => {
    await Clipboard.setStringAsync(text);
    setErrorMessage('Copied to clipboard.');
    setTimeout(() => setErrorMessage(''), 1600);
  };

  return (
    <LinearGradient colors={['#f4faff', '#f8f9ff', '#fbfdff']} locations={[0, 0.52, 1]} style={styles.root}>
      <StatusBar style="dark" />
      <View pointerEvents="none" style={StyleSheet.absoluteFill}>
        <Animated.View style={[styles.aura, styles.auraBlue, { transform: [{ translateY: heroShift }] }]} />
        <Animated.View style={[styles.aura, styles.auraMint, { transform: [{ translateY: Animated.multiply(heroShift, -0.7) }] }]} />
        <View style={styles.auraPeach} />
      </View>

      <SafeAreaView style={styles.safe} edges={['top', 'bottom']}>
        <KeyboardAvoidingView
          style={styles.layout}
          behavior={Platform.OS === 'ios' ? 'padding' : undefined}
          keyboardVerticalOffset={Platform.OS === 'ios' ? 4 : 0}
        >
          <View style={styles.header}>
            <View style={styles.brand}>
              <Image source={require('./assets/saryu.png')} style={styles.logo} />
              <View>
                <Text style={styles.brandName}>saryu</Text>
                <Text style={styles.brandSub}>your quiet study space</Text>
              </View>
            </View>
            <GlassButton onPress={() => void clearChat()} disabled={busy} accessibilityLabel="Start a new chat" style={styles.newChatButton}>
              <Feather name="plus" size={21} color="#255071" />
            </GlassButton>
          </View>

          {workspace === 'Study' ? (
            <View style={styles.modeWrap}>
              <GlassSurface radius={18} style={styles.modeRail}>
                {(['Study', 'Quiz', 'Hints'] as StudyMode[]).map((mode) => (
                  <Pressable
                    key={mode}
                    accessibilityRole="button"
                    accessibilityState={{ selected: studyMode === mode }}
                    onPress={() => setStudyMode(mode)}
                    style={[styles.modeButton, studyMode === mode && styles.modeSelected]}
                  >
                    <Text style={[styles.modeText, studyMode === mode && styles.modeTextSelected]}>{mode}</Text>
                  </Pressable>
                ))}
              </GlassSurface>
              <Text style={styles.offlineLabel}>
                <View style={[styles.onlineDot, modelState === 'ready' && styles.readyDot]} />
                {modelState === 'ready' ? 'On device' : 'Offline AI'}
              </Text>
            </View>
          ) : (
            <View style={styles.codeHeaderRow}>
              <View>
                <Text style={styles.workspaceEyebrow}>WORKSPACE</Text>
                <Text style={styles.workspaceTitle}>Code, then create.</Text>
              </View>
              <GlassSurface radius={17} style={styles.codeToggle}>
                {(['Chat', 'Preview'] as const).map((pane) => (
                  <Pressable
                    key={pane}
                    accessibilityRole="button"
                    onPress={() => pane === 'Preview' && latestHtml ? openPreview() : setCodePane(pane)}
                    style={[styles.paneButton, codePane === pane && styles.paneSelected]}
                  >
                    <Text style={[styles.paneText, codePane === pane && styles.paneTextSelected]}>{pane}</Text>
                  </Pressable>
                ))}
              </GlassSurface>
            </View>
          )}

          {workspace === 'Code' && codePane === 'Preview' ? (
            <View style={styles.previewWrap}>
              {previewHtml ? (
                <View style={styles.previewFrame}>
                  <WebView
                    originWhitelist={['about:blank']}
                    source={{ html: previewHtml, baseUrl: 'about:blank' }}
                    javaScriptEnabled
                    domStorageEnabled={false}
                    allowFileAccess={false}
                    allowUniversalAccessFromFileURLs={false}
                    setSupportMultipleWindows={false}
                    onShouldStartLoadWithRequest={(request) => request.url.startsWith('about:blank')}
                    style={styles.previewWeb}
                  />
                </View>
              ) : (
                <View style={styles.emptyPreview}>
                  <View style={styles.previewMark}><Feather name="play" size={19} color="#2675bd" /></View>
                  <Text style={styles.emptyTitle}>Your preview will appear here</Text>
                  <Text style={styles.emptySub}>Ask Saryu to make a small browser game in the Code workspace.</Text>
                  <GlassButton onPress={() => setCodePane('Chat')} style={styles.backToCode}>
                    <Text style={styles.backToCodeText}>Back to code</Text>
                  </GlassButton>
                </View>
              )}
              {previewHtml && (
                <GlassButton onPress={() => setCodePane('Chat')} style={styles.previewFooter}>
                  <Feather name="code" size={15} color="#355a7a" />
                  <Text style={styles.previewFooterText}>Back to conversation</Text>
                </GlassButton>
              )}
            </View>
          ) : (
            <ScrollView
              ref={scrollRef}
              style={styles.scroll}
              contentContainerStyle={messages.length ? styles.chatContent : styles.welcomeContent}
              keyboardShouldPersistTaps="handled"
              showsVerticalScrollIndicator={false}
            >
              {messages.length === 0 ? (
                <View style={styles.welcome}>
                  <Animated.View style={[styles.orbWrap, { transform: [{ translateY: heroShift }] }]}>
                    <LinearGradient
                      colors={['#bcecff', '#e1f7ff', '#dceaff']}
                      start={{ x: 0.12, y: 0.08 }}
                      end={{ x: 0.87, y: 0.95 }}
                      style={styles.orb}
                    >
                      <Image source={require('./assets/saryu.png')} style={styles.orbLogo} />
                    </LinearGradient>
                  </Animated.View>
                  <Text style={styles.kicker}>{workspace === 'Code' ? 'A SPACE TO MAKE' : 'A LITTLE ROOM TO THINK'}</Text>
                  <Text style={styles.welcomeTitle}>
                    {workspace === 'Code' ? 'Make something\nthat works.' : 'What are you\nworking on?'}
                  </Text>
                  <Text style={styles.welcomeSub}>
                    {workspace === 'Code'
                      ? 'Describe a small project, ask about code, or make a browser game.'
                      : 'Ask, learn, or try a quick quiz. Saryu keeps your work on this phone.'}
                  </Text>
                  {workspace === 'Study' && (
                    <View style={styles.starters}>
                      {starterPrompts.map((item, index) => (
                        <Pressable
                          key={item.label}
                          accessibilityRole="button"
                          onPress={() => {
                            setStudyMode(index === 1 ? 'Quiz' : index === 2 ? 'Hints' : 'Study');
                          void send(item.prompt, index === 1 ? 'Quiz' : index === 2 ? 'Hints' : 'Study');
                          }}
                          style={({ pressed }) => [styles.starterCard, pressed && styles.starterPressed]}
                        >
                          <View style={[styles.starterIcon, index === 1 && styles.starterIconBlue, index === 2 && styles.starterIconMint]}>
                            <Feather name={index === 1 ? 'help-circle' : index === 2 ? 'sun' : 'book-open'} size={16} color={index === 1 ? '#4c86c3' : index === 2 ? '#4a9582' : '#5288a7'} />
                          </View>
                          <Text style={styles.starterLabel}>{item.label}</Text>
                          <Feather name="arrow-up-right" size={15} color="#7e97aa" />
                        </Pressable>
                      ))}
                    </View>
                  )}
                </View>
              ) : (
                messages.map((message) => (
                  <View key={message.id} style={message.role === 'user' ? styles.userRow : styles.assistantRow}>
                    {message.role === 'assistant' && (
                      <Image source={require('./assets/saryu.png')} style={styles.messageLogo} />
                    )}
                    <View style={[styles.messageBubble, message.role === 'user' ? styles.userBubble : styles.assistantBubble]}>
                      {message.role === 'assistant' ? (
                        <>
                          {message.content ? (
                            <Markdown style={markdownStyles}>{message.content}</Markdown>
                          ) : (
                            <View style={styles.thinkingRow}>
                              <ActivityIndicator size="small" color="#5f9bcc" />
                              <Text style={styles.thinkingText}>Thinking on this phone</Text>
                            </View>
                          )}
                          {!!extractHtml(message.content) && (
                            <GlassButton onPress={() => openPreview(extractHtml(message.content) ?? undefined)} style={styles.previewButton}>
                              <Feather name="play" size={15} color="#286fa8" />
                              <Text style={styles.previewButtonText}>Preview game</Text>
                            </GlassButton>
                          )}
                          {!!message.content && !busy && (
                            <Pressable onPress={() => void copyLatest(message.content)} style={styles.copyButton}>
                              <Feather name="copy" size={13} color="#8294a2" />
                              <Text style={styles.copyText}>Copy</Text>
                            </Pressable>
                          )}
                        </>
                      ) : (
                        <Text style={styles.userText}>{message.content}</Text>
                      )}
                    </View>
                  </View>
                ))
              )}

              {modelState === 'missing' || modelState === 'error' ? (
                <GlassSurface style={styles.modelCard} radius={20}>
                  <View style={styles.modelCardTop}>
                    <View style={styles.modelIcon}><Feather name="download-cloud" size={18} color="#477fa7" /></View>
                    <View style={styles.modelCopy}>
                      <Text style={styles.modelTitle}>Set up offline Saryu</Text>
                      <Text style={styles.modelNote}>One-time download · about 1.3 GB · stays on this phone</Text>
                    </View>
                  </View>
                  <GlassButton onPress={() => void startDownload()} style={styles.downloadButton} glass={false}>
                    <Feather name="arrow-down" size={15} color="#fff" />
                    <Text style={styles.downloadText}>{modelState === 'error' ? 'Retry download' : 'Download model'}</Text>
                  </GlassButton>
                  {errorMessage ? <Text style={styles.errorText}>{errorMessage}</Text> : null}
                </GlassSurface>
              ) : null}

              {modelState === 'downloading' ? (
                <GlassSurface style={styles.modelCard} radius={20}>
                  <View style={styles.modelCardTop}>
                    <ActivityIndicator size="small" color="#4e91bd" />
                    <View style={styles.modelCopy}>
                      <Text style={styles.modelTitle}>Bringing Saryu to your phone</Text>
                      <Text style={styles.modelNote}>
                        {downloadProgress?.totalBytes
                          ? `${formatBytes(downloadProgress.receivedBytes)} of ${formatBytes(downloadProgress.totalBytes)}`
                          : 'Connecting to the model download…'}
                      </Text>
                    </View>
                    <Text style={styles.progressLabel}>{Math.round(progressPercent)}%</Text>
                  </View>
                  <View style={styles.progressTrack}>
                    <View style={[styles.progressBar, { width: `${Math.max(2, progressPercent)}%` }]} />
                  </View>
                  <Text style={styles.modelFinePrint}>Keep Saryu open until verification finishes.</Text>
                </GlassSurface>
              ) : null}
              {modelState === 'loading' ? (
                <GlassSurface style={styles.loadingCard} radius={18}>
                  <ActivityIndicator size="small" color="#4e91bd" />
                  <Text style={styles.loadingText}>Loading your on-device model…</Text>
                </GlassSurface>
              ) : null}
            </ScrollView>
          )}

          {errorMessage && modelState === 'ready' ? <Text accessibilityLiveRegion="polite" style={styles.toast}>{errorMessage}</Text> : null}

          <View style={styles.composerArea}>
            <GlassSurface style={styles.composer} radius={25}>
              <TextInput
                value={draft}
                onChangeText={setDraft}
                multiline
                maxLength={6000}
                returnKeyType="default"
                placeholder={workspace === 'Code' ? 'Describe what you want to make…' : studyMode === 'Quiz' ? 'Your answer, or a topic for a quiz…' : 'Ask Saryu anything…'}
                placeholderTextColor="#8fa0ae"
                style={styles.input}
                editable={!busy}
                accessibilityLabel="Message Saryu"
              />
              <GlassButton
                onPress={() => void send()}
                glass={false}
                disabled={!draft.trim() || busy || modelState !== 'ready'}
                style={styles.sendButton}
                accessibilityLabel="Send message"
              >
                {busy ? <ActivityIndicator size="small" color="#fff" /> : <Feather name="arrow-up" size={19} color="#fff" />}
              </GlassButton>
            </GlassSurface>
            <View style={styles.bottomRow}>
              <Text style={styles.privacyLine}>
                <Feather name="lock" size={11} color="#90a0ad" />  {modelState === 'ready' ? 'Your chat stays on this phone' : 'On-device answers after setup'}
              </Text>
              <View style={styles.bottomTabs}>
                {(['Study', 'Code'] as Workspace[]).map((item) => (
                  <Pressable
                    key={item}
                    accessibilityRole="tab"
                    disabled={busy}
                    accessibilityState={{ selected: workspace === item }}
                    onPress={() => selectWorkspace(item)}
                    style={[styles.tab, workspace === item && styles.activeTab]}
                  >
                    <Feather name={item === 'Study' ? 'book-open' : 'code'} size={15} color={workspace === item ? '#2677b4' : '#8a98a3'} />
                    <Text style={[styles.tabText, workspace === item && styles.activeTabText]}>{item}</Text>
                  </Pressable>
                ))}
              </View>
            </View>
          </View>
        </KeyboardAvoidingView>
      </SafeAreaView>
    </LinearGradient>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <AppContent />
    </SafeAreaProvider>
  );
}

const markdownStyles = {
  body: { color: '#33495a', fontSize: 15, lineHeight: 23 },
  paragraph: { marginTop: 0, marginBottom: 11 },
  heading1: { color: '#173a55', fontSize: 23, fontWeight: '700', marginTop: 9, marginBottom: 7 },
  heading2: { color: '#173a55', fontSize: 20, fontWeight: '700', marginTop: 8, marginBottom: 6 },
  heading3: { color: '#284b64', fontSize: 17, fontWeight: '700', marginTop: 7, marginBottom: 4 },
  strong: { color: '#203d53', fontWeight: '700' },
  bullet_list: { marginVertical: 4 },
  ordered_list: { marginVertical: 4 },
  list_item: { marginVertical: 2 },
  code_inline: { color: '#126b98', backgroundColor: '#edf7fc', borderRadius: 4, fontSize: 13 },
  fence: { color: '#e8f4ff', backgroundColor: '#172837', borderRadius: 13, marginVertical: 7, padding: 13, fontSize: 12.5, lineHeight: 19 },
  code_block: { color: '#e8f4ff', backgroundColor: '#172837', borderRadius: 13, marginVertical: 7, padding: 13, fontSize: 12.5, lineHeight: 19 },
  blockquote: { backgroundColor: '#f4f8fb', borderColor: '#b5d8ec', borderLeftWidth: 3, paddingHorizontal: 10 },
  link: { color: '#267bb9' },
};

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: '#f7fbff' },
  safe: { flex: 1 },
  layout: { flex: 1 },
  aura: { position: 'absolute', borderRadius: 999 },
  auraBlue: { top: 92, right: -74, width: 190, height: 190, backgroundColor: 'rgba(178,224,255,0.25)' },
  auraMint: { top: 330, left: -80, width: 170, height: 170, backgroundColor: 'rgba(201,242,230,0.2)' },
  auraPeach: { position: 'absolute', width: 125, height: 125, borderRadius: 100, right: 20, bottom: 155, backgroundColor: 'rgba(255,229,217,0.16)' },
  header: { minHeight: 68, paddingHorizontal: 22, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  brand: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  logo: { width: 37, height: 37, borderRadius: 13 },
  brandName: { color: '#173d59', fontSize: 20, fontWeight: '700', letterSpacing: -0.6 },
  brandSub: { color: '#8699a8', fontSize: 11, marginTop: 1 },
  newChatButton: { width: 44, height: 44, borderRadius: 15, backgroundColor: 'rgba(255,255,255,0.3)' },
  modeWrap: { paddingHorizontal: 22, paddingTop: 4, paddingBottom: 8, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  modeRail: { padding: 3, flexDirection: 'row', backgroundColor: 'rgba(255,255,255,0.36)' },
  modeButton: { minWidth: 62, minHeight: 35, alignItems: 'center', justifyContent: 'center', borderRadius: 14, paddingHorizontal: 11 },
  modeSelected: { backgroundColor: '#e6f3fc' },
  modeText: { color: '#7e909d', fontSize: 12.5, fontWeight: '600' },
  modeTextSelected: { color: '#2d719f' },
  offlineLabel: { color: '#80929f', fontSize: 11, marginRight: 2 },
  onlineDot: { width: 6, height: 6, borderRadius: 5, backgroundColor: '#b1bec8', marginRight: 6 },
  readyDot: { backgroundColor: '#56ae8c' },
  codeHeaderRow: { minHeight: 61, paddingHorizontal: 22, paddingTop: 5, paddingBottom: 7, alignItems: 'center', justifyContent: 'space-between', flexDirection: 'row' },
  workspaceEyebrow: { color: '#8da0ae', fontSize: 9, fontWeight: '700', letterSpacing: 1.6 },
  workspaceTitle: { color: '#23455e', fontSize: 19, fontWeight: '600', marginTop: 3, letterSpacing: -0.35 },
  codeToggle: { flexDirection: 'row', padding: 3, backgroundColor: 'rgba(255,255,255,0.37)' },
  paneButton: { minHeight: 32, minWidth: 63, borderRadius: 13, alignItems: 'center', justifyContent: 'center' },
  paneSelected: { backgroundColor: '#e5f3fd' },
  paneText: { color: '#8295a2', fontSize: 11.5, fontWeight: '600' },
  paneTextSelected: { color: '#2c719e' },
  scroll: { flex: 1 },
  welcomeContent: { flexGrow: 1, justifyContent: 'center', paddingHorizontal: 23, paddingTop: 9, paddingBottom: 15 },
  chatContent: { paddingHorizontal: 17, paddingTop: 11, paddingBottom: 20, gap: 12 },
  welcome: { alignItems: 'center', width: '100%' },
  orbWrap: { marginBottom: 17 },
  orb: { width: 94, height: 94, borderRadius: 48, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(255,255,255,0.84)', shadowColor: '#a4d5f2', shadowOpacity: 0.45, shadowRadius: 18, shadowOffset: { width: 0, height: 8 }, elevation: 5 },
  orbLogo: { width: 67, height: 67, borderRadius: 34, opacity: 0.9 },
  kicker: { color: '#7e9cac', fontSize: 9, fontWeight: '700', letterSpacing: 2.2, marginBottom: 8 },
  welcomeTitle: { textAlign: 'center', color: '#1b415e', fontSize: 35, lineHeight: 40, letterSpacing: -1.25, fontWeight: '600' },
  welcomeSub: { color: '#7d909d', textAlign: 'center', maxWidth: 290, fontSize: 13, lineHeight: 20, marginTop: 10 },
  starters: { width: '100%', gap: 8, marginTop: 25 },
  starterCard: { minHeight: 53, width: '100%', flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 13, borderRadius: 17, backgroundColor: 'rgba(255,255,255,0.54)', borderColor: 'rgba(255,255,255,0.8)', borderWidth: 1 },
  starterPressed: { transform: [{ scale: 0.985 }], backgroundColor: 'rgba(232,244,253,0.88)' },
  starterIcon: { width: 29, height: 29, borderRadius: 11, backgroundColor: '#eef7fc', alignItems: 'center', justifyContent: 'center' },
  starterIconBlue: { backgroundColor: '#edf2ff' },
  starterIconMint: { backgroundColor: '#edfaf4' },
  starterLabel: { color: '#466276', fontSize: 13, fontWeight: '500', flex: 1 },
  assistantRow: { flexDirection: 'row', alignItems: 'flex-start', gap: 8, paddingRight: 14 },
  userRow: { flexDirection: 'row', justifyContent: 'flex-end', paddingLeft: 39 },
  messageLogo: { width: 26, height: 26, borderRadius: 10, marginTop: 3 },
  messageBubble: { borderRadius: 19, paddingHorizontal: 14, paddingVertical: 12, maxWidth: '100%' },
  assistantBubble: { backgroundColor: 'rgba(255,255,255,0.81)', borderColor: 'rgba(228,239,247,0.9)', borderWidth: 1, flexShrink: 1 },
  userBubble: { backgroundColor: '#deeffb', borderBottomRightRadius: 7 },
  userText: { color: '#264862', fontSize: 14.5, lineHeight: 21 },
  thinkingRow: { flexDirection: 'row', alignItems: 'center', gap: 8, paddingVertical: 3 },
  thinkingText: { color: '#8498a5', fontSize: 12 },
  previewButton: { minHeight: 37, alignSelf: 'flex-start', paddingHorizontal: 12, marginTop: 3, flexDirection: 'row', gap: 7, borderRadius: 13, backgroundColor: '#eff7fd' },
  previewButtonText: { color: '#286fa8', fontSize: 12, fontWeight: '600' },
  copyButton: { flexDirection: 'row', alignItems: 'center', gap: 5, minHeight: 32, alignSelf: 'flex-start', marginTop: 4, paddingRight: 6 },
  copyText: { color: '#8294a2', fontSize: 11 },
  modelCard: { marginTop: 13, padding: 14, backgroundColor: 'rgba(255,255,255,0.68)' },
  modelCardTop: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  modelIcon: { width: 34, height: 34, borderRadius: 13, backgroundColor: '#eaf5fb', alignItems: 'center', justifyContent: 'center' },
  modelCopy: { flex: 1 },
  modelTitle: { color: '#34556d', fontSize: 13, fontWeight: '600' },
  modelNote: { color: '#8699a6', fontSize: 10.5, lineHeight: 15, marginTop: 3 },
  downloadButton: { minHeight: 42, marginTop: 13, flexDirection: 'row', gap: 7, borderRadius: 14, backgroundColor: '#438ec0' },
  downloadText: { color: '#fff', fontSize: 12.5, fontWeight: '600' },
  errorText: { color: '#a85c5c', fontSize: 11, marginTop: 8 },
  progressLabel: { color: '#5686a6', fontSize: 11, fontWeight: '700' },
  progressTrack: { height: 5, overflow: 'hidden', borderRadius: 4, marginTop: 13, backgroundColor: '#e2edf4' },
  progressBar: { height: '100%', borderRadius: 4, backgroundColor: '#4f9ccc' },
  modelFinePrint: { marginTop: 8, color: '#8a9ba6', fontSize: 10 },
  loadingCard: { marginTop: 13, minHeight: 49, flexDirection: 'row', alignItems: 'center', gap: 10, paddingHorizontal: 15 },
  loadingText: { color: '#718897', fontSize: 12 },
  composerArea: { paddingHorizontal: 15, paddingTop: 8, paddingBottom: 4 },
  composer: { minHeight: 58, paddingLeft: 17, paddingRight: 7, paddingVertical: 6, flexDirection: 'row', alignItems: 'flex-end', backgroundColor: 'rgba(255,255,255,0.52)' },
  input: { flex: 1, maxHeight: 116, minHeight: 43, color: '#27485e', fontSize: 14, lineHeight: 19, paddingVertical: 11, paddingRight: 8 },
  sendButton: { width: 44, height: 44, borderRadius: 17, backgroundColor: '#438dc0', marginBottom: 0 },
  bottomRow: { minHeight: 43, paddingHorizontal: 2, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  privacyLine: { color: '#91a0ab', fontSize: 9.5 },
  bottomTabs: { flexDirection: 'row', gap: 4 },
  tab: { minHeight: 35, minWidth: 73, paddingHorizontal: 10, flexDirection: 'row', gap: 6, borderRadius: 13, alignItems: 'center', justifyContent: 'center' },
  activeTab: { backgroundColor: 'rgba(232,244,252,0.74)' },
  tabText: { color: '#8a98a3', fontSize: 11, fontWeight: '500' },
  activeTabText: { color: '#367cab' },
  toast: { position: 'absolute', bottom: 92, alignSelf: 'center', borderRadius: 14, overflow: 'hidden', paddingHorizontal: 13, paddingVertical: 8, backgroundColor: '#e9f4fb', color: '#4d6d84', fontSize: 11 },
  previewWrap: { flex: 1, paddingHorizontal: 13, paddingBottom: 7 },
  previewFrame: { flex: 1, overflow: 'hidden', borderRadius: 21, backgroundColor: '#fff', borderColor: '#e6eef4', borderWidth: 1 },
  previewWeb: { flex: 1, backgroundColor: '#fff' },
  emptyPreview: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 35 },
  previewMark: { width: 46, height: 46, borderRadius: 17, backgroundColor: 'rgba(224,242,252,0.76)', alignItems: 'center', justifyContent: 'center', marginBottom: 13 },
  emptyTitle: { color: '#315570', fontSize: 17, fontWeight: '600', textAlign: 'center' },
  emptySub: { color: '#8294a1', fontSize: 12, lineHeight: 18, textAlign: 'center', marginTop: 7 },
  backToCode: { minHeight: 39, paddingHorizontal: 13, borderRadius: 14, marginTop: 17, backgroundColor: 'rgba(255,255,255,0.75)' },
  backToCodeText: { color: '#477493', fontSize: 12, fontWeight: '600' },
  previewFooter: { minHeight: 40, marginTop: 7, alignSelf: 'center', paddingHorizontal: 14, flexDirection: 'row', gap: 7, borderRadius: 14, backgroundColor: 'rgba(255,255,255,0.6)' },
  previewFooterText: { color: '#56728a', fontSize: 11.5 },
});

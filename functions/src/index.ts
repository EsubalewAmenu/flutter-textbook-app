import {getAuth} from "firebase-admin/auth";
import {initializeApp} from "firebase-admin/app";
import {
  FieldValue,
  getFirestore,
  Timestamp,
} from "firebase-admin/firestore";
import {defineSecret} from "firebase-functions/params";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {
  CallableRequest,
  HttpsError,
  onCall,
  onRequest,
  Request,
} from "firebase-functions/v2/https";
import {fetchQuizQuestions, normalizeQuizKey, quizBankCandidates} from "./quiz_utils";

initializeApp();

const db = getFirestore();
const region = "europe-west1";
const maxPlayers = 8;
const questionLimit = 10;
const questionDurationMs = 20_000;
const revealDurationMs = 3_000;
const roomLifetimeMs = 2 * 60 * 60 * 1000;
const roomCodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const quizSyncKey = defineSecret("QUIZ_SYNC_KEY");
const callableOptions = {region};

type CallableData = Record<string, unknown>;

interface QuizQuestion {
  prompt: string;
  options: string[];
  correctOption: number;
  explanation: string;
}

interface AuthProfile {
  uid: string;
  displayName: string;
  photoUrl: string | null;
}

async function requireAuth(request: CallableRequest<CallableData>): Promise<AuthProfile> {
  if (request.auth) {
    const token = request.auth.token;
    const displayName = typeof token.name === "string" && token.name.trim() ?
      token.name.trim() : "Player";
    const photoUrl = typeof token.picture === "string" ? token.picture : null;
    return {uid: request.auth.uid, displayName, photoUrl};
  }

  const idToken = request.data.idToken;
  if (typeof idToken !== "string" || !idToken.trim()) {
    throw new HttpsError("unauthenticated", "Sign-in is required.");
  }

  const token = await getAuth().verifyIdToken(idToken);
  const displayName = typeof token.name === "string" && token.name.trim() ?
    token.name.trim() : "Player";
  const photoUrl = typeof token.picture === "string" ? token.picture : null;
  return {uid: token.uid, displayName, photoUrl};
}

function requiredString(
  data: CallableData,
  key: string,
  maxLength = 180,
): string {
  const value = data[key];
  if (typeof value !== "string" || !value.trim()) {
    throw new HttpsError("invalid-argument", `${key} is required.`);
  }
  return value.trim().slice(0, maxLength);
}

function roomCode(): string {
  let code = "";
  for (let index = 0; index < 6; index += 1) {
    code += roomCodeAlphabet[Math.floor(Math.random() * roomCodeAlphabet.length)];
  }
  return code;
}

function shuffled<T>(values: T[]): T[] {
  const copy = [...values];
  for (let index = copy.length - 1; index > 0; index -= 1) {
    const target = Math.floor(Math.random() * (index + 1));
    [copy[index], copy[target]] = [copy[target], copy[index]];
  }
  return copy;
}

function publicQuestion(question: QuizQuestion): Record<string, unknown> {
  return {
    prompt: question.prompt,
    options: question.options,
  };
}

function questionFromData(data: FirebaseFirestore.DocumentData): QuizQuestion {
  return {
    prompt: String(data.prompt ?? ""),
    options: Array.isArray(data.options) ? data.options.map(String) : [],
    correctOption: Number(data.correctOption),
    explanation: String(data.explanation ?? ""),
  };
}

function playerData(profile: AuthProfile, now: Timestamp) {
  return {
    uid: profile.uid,
    displayName: profile.displayName,
    photoUrl: profile.photoUrl,
    active: true,
    connected: true,
    score: 0,
    totalTimeMs: 0,
    answeredRound: -1,
    lastCorrect: null,
    lastResponseMs: null,
    joinedAt: now,
  };
}

async function profileFromHttpRequest(
  request: Request,
): Promise<AuthProfile> {
  const header = request.get("authorization");
  const match = /^Bearer\s+(.+)$/i.exec(header ?? "");
  if (!match) {
    throw new HttpsError("unauthenticated", "Sign-in is required.");
  }
  const token = await getAuth().verifyIdToken(match[1]);
  const displayName = typeof token.name === "string" && token.name.trim() ?
    token.name.trim() : "Player";
  const photoUrl = typeof token.picture === "string" ? token.picture : null;
  return {uid: token.uid, displayName, photoUrl};
}

async function createRoomForProfile(
  profile: AuthProfile,
  data: CallableData,
): Promise<Record<string, string>> {
  const quizKey = normalizeQuizKey(requiredString(data, "quizKey", 120));
  const title = requiredString(data, "title", 180);
  let bankRef = db.collection("quizBanks").doc(quizKey);
  let bankDoc = await bankRef.get();
  if (!bankDoc.exists) {
    const candidates = quizBankCandidates(requiredString(data, "quizKey", 120));
    for (const candidate of candidates) {
      const candidateRef = db.collection("quizBanks").doc(candidate);
      const candidateDoc = await candidateRef.get();
      if (candidateDoc.exists) {
        bankRef = candidateRef;
        bankDoc = candidateDoc;
        break;
      }
    }
  }
  if (!bankDoc.exists) {
    const questions = await fetchQuizQuestions(requiredString(data, "quizKey", 120));
    if (questions.length === 0) {
      throw new HttpsError(
        "failed-precondition",
        "This chapter has not been synced for multiplayer yet.",
      );
    }

    const batch = db.batch();
    batch.set(bankRef, {
      title,
      questionCount: questions.length,
      syncedAt: Timestamp.now(),
      source: "google-sheets",
    });
    questions.forEach((question, index) => {
      const id = `q_${String(index + 1).padStart(4, "0")}`;
      batch.set(bankRef.collection("questions").doc(id), question);
    });
    await batch.commit();
    bankDoc = await bankRef.get();
  }

  const questionSnapshot = await bankRef.collection("questions").limit(250).get();
  if (questionSnapshot.empty) {
    throw new HttpsError("failed-precondition", "No multiplayer questions are available.");
  }
  const questionOrder = shuffled(questionSnapshot.docs.map((doc) => doc.id))
    .slice(0, questionLimit);
  const now = Timestamp.now();
  const expiresAt = Timestamp.fromMillis(now.toMillis() + roomLifetimeMs);

  for (let attempt = 0; attempt < 8; attempt += 1) {
    const code = roomCode();
    const roomRef = db.collection("rooms").doc();
    const codeRef = db.collection("roomCodes").doc(code);
    try {
      await db.runTransaction(async (transaction) => {
        const existingCode = await transaction.get(codeRef);
        if (existingCode.exists) throw new Error("ROOM_CODE_COLLISION");
        transaction.set(codeRef, {roomId: roomRef.id, expiresAt});
        transaction.set(roomRef, {
          code,
          quizKey,
          title,
          hostUid: profile.uid,
          status: "lobby",
          phase: "lobby",
          currentRound: -1,
          questionCount: questionOrder.length,
          questionOrder,
          playerCount: 1,
          maxPlayers,
          questionDurationMs,
          revealDurationMs,
          createdAt: now,
          expiresAt,
        });
        transaction.set(
          roomRef.collection("players").doc(profile.uid),
          playerData(profile, now),
        );
      });
      return {roomId: roomRef.id, code};
    } catch (error) {
      if (error instanceof Error && error.message === "ROOM_CODE_COLLISION") {
        continue;
      }
      throw error;
    }
  }
  throw new HttpsError("resource-exhausted", "Could not allocate a room code.");
}

export const createRoom = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    return createRoomForProfile(profile, request.data);
  },
);

export const createRoomHttp = onRequest(
  {region, cors: false},
  async (request, response) => {
    if (request.method !== "POST") {
      response.status(405).json({error: "POST required"});
      return;
    }
    try {
      const profile = await profileFromHttpRequest(request);
      const result = await createRoomForProfile(
        profile,
        request.body as CallableData,
      );
      response.json(result);
    } catch (error) {
      if (error instanceof HttpsError) {
        response.status(error.httpErrorCode.status).json({
          error: error.message,
          code: error.code,
        });
        return;
      }
      const message = error instanceof Error ? error.message : "Could not create room.";
      console.error("createRoomHttp failed", message);
      response.status(500).json({error: message});
    }
  },
);

export const joinRoom = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    const code = requiredString(request.data, "code", 6).toUpperCase();
    const codeRef = db.collection("roomCodes").doc(code);
    const now = Timestamp.now();
    let roomId = "";

    await db.runTransaction(async (transaction) => {
      const codeSnapshot = await transaction.get(codeRef);
      if (!codeSnapshot.exists) {
        throw new HttpsError("not-found", "Room not found.");
      }
      roomId = String(codeSnapshot.get("roomId"));
      const roomRef = db.collection("rooms").doc(roomId);
      const playerRef = roomRef.collection("players").doc(profile.uid);
      const [roomSnapshot, playerSnapshot] = await Promise.all([
        transaction.get(roomRef),
        transaction.get(playerRef),
      ]);
      if (!roomSnapshot.exists) throw new HttpsError("not-found", "Room not found.");
      const room = roomSnapshot.data()!;
      if ((room.expiresAt as Timestamp).toMillis() <= now.toMillis()) {
        throw new HttpsError("deadline-exceeded", "This room has expired.");
      }
      if (room.status !== "lobby" && !playerSnapshot.exists) {
        throw new HttpsError("failed-precondition", "This game has already started.");
      }
      if (!playerSnapshot.exists && Number(room.playerCount) >= maxPlayers) {
        throw new HttpsError("resource-exhausted", "This room is full.");
      }

      if (playerSnapshot.exists) {
        transaction.update(playerRef, {
          displayName: profile.displayName,
          photoUrl: profile.photoUrl,
          active: true,
          connected: true,
        });
      } else {
        transaction.set(playerRef, playerData(profile, now));
        transaction.update(roomRef, {playerCount: FieldValue.increment(1)});
      }
    });
    return {roomId, code};
  },
);

export const startGame = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    const roomId = requiredString(request.data, "roomId", 120);
    const roomRef = db.collection("rooms").doc(roomId);

    await db.runTransaction(async (transaction) => {
      const roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) throw new HttpsError("not-found", "Room not found.");
      const room = roomSnapshot.data()!;
      if (room.hostUid !== profile.uid) {
        throw new HttpsError("permission-denied", "Only the host can start the game.");
      }
      if (room.status !== "lobby") {
        throw new HttpsError("failed-precondition", "The game has already started.");
      }
      if (Number(room.playerCount) < 2) {
        throw new HttpsError("failed-precondition", "At least two players are required.");
      }
      const firstQuestionId = (room.questionOrder as string[])[0];
      const questionRef = db.collection("quizBanks").doc(String(room.quizKey))
        .collection("questions").doc(firstQuestionId);
      const questionSnapshot = await transaction.get(questionRef);
      if (!questionSnapshot.exists) {
        throw new HttpsError("data-loss", "A quiz question is missing.");
      }
      const now = Timestamp.now();
      transaction.update(roomRef, {
        status: "playing",
        phase: "question",
        currentRound: 0,
        currentQuestion: publicQuestion(questionFromData(questionSnapshot.data()!)),
        openedAt: now,
        phaseEndsAt: Timestamp.fromMillis(now.toMillis() + questionDurationMs),
        correctOption: FieldValue.delete(),
        explanation: FieldValue.delete(),
        startedAt: now,
      });
    });
    return {ok: true};
  },
);

export const submitAnswer = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    const roomId = requiredString(request.data, "roomId", 120);
    const selectedOption = request.data.selectedOption;
    if (!Number.isInteger(selectedOption)) {
      throw new HttpsError("invalid-argument", "selectedOption must be an integer.");
    }
    const selected = Number(selectedOption);
    const roomRef = db.collection("rooms").doc(roomId);
    let submittedRound = -1;
    let wasCorrect = false;

    await db.runTransaction(async (transaction) => {
      const roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) throw new HttpsError("not-found", "Room not found.");
      const room = roomSnapshot.data()!;
      if (room.status !== "playing" || room.phase !== "question") {
        throw new HttpsError("failed-precondition", "Answers are closed.");
      }
      const now = Timestamp.now();
      const deadline = room.phaseEndsAt as Timestamp;
      if (now.toMillis() > deadline.toMillis()) {
        throw new HttpsError("deadline-exceeded", "Time is up for this question.");
      }
      submittedRound = Number(room.currentRound);
      const questionId = (room.questionOrder as string[])[submittedRound];
      const questionRef = db.collection("quizBanks").doc(String(room.quizKey))
        .collection("questions").doc(questionId);
      const playerRef = roomRef.collection("players").doc(profile.uid);
      const submissionRef = roomRef.collection("submissions")
        .doc(`${submittedRound}_${profile.uid}`);
      const [questionSnapshot, playerSnapshot, submissionSnapshot] = await Promise.all([
        transaction.get(questionRef),
        transaction.get(playerRef),
        transaction.get(submissionRef),
      ]);
      if (!playerSnapshot.exists || playerSnapshot.get("active") !== true) {
        throw new HttpsError("permission-denied", "You are not an active player.");
      }
      if (submissionSnapshot.exists || Number(playerSnapshot.get("answeredRound")) >= submittedRound) {
        throw new HttpsError("already-exists", "You already answered this question.");
      }
      if (!questionSnapshot.exists) throw new HttpsError("data-loss", "Question missing.");
      const question = questionFromData(questionSnapshot.data()!);
      if (selected < 0 || selected >= question.options.length) {
        throw new HttpsError("invalid-argument", "Selected option is out of range.");
      }
      wasCorrect = selected === question.correctOption;
      const openedAt = room.openedAt as Timestamp;
      const elapsedMs = Math.max(
        0,
        Math.min(questionDurationMs, now.toMillis() - openedAt.toMillis()),
      );
      const rankingTimeMs = wasCorrect ? elapsedMs : questionDurationMs;
      transaction.set(submissionRef, {
        uid: profile.uid,
        round: submittedRound,
        selectedOption: selected,
        correct: wasCorrect,
        elapsedMs,
        rankingTimeMs,
        submittedAt: now,
      });
      transaction.update(playerRef, {
        score: FieldValue.increment(wasCorrect ? 1 : 0),
        totalTimeMs: FieldValue.increment(rankingTimeMs),
        answeredRound: submittedRound,
        lastCorrect: wasCorrect,
        lastResponseMs: rankingTimeMs,
      });
    });

    await closeQuestionIfReady(roomRef, false);
    return {correct: wasCorrect, round: submittedRound};
  },
);

export const advanceGame = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    const roomId = requiredString(request.data, "roomId", 120);
    const roomRef = db.collection("rooms").doc(roomId);
    const player = await roomRef.collection("players").doc(profile.uid).get();
    if (!player.exists || player.get("active") !== true) {
      throw new HttpsError("permission-denied", "You are not an active player.");
    }
    const room = await roomRef.get();
    if (!room.exists) throw new HttpsError("not-found", "Room not found.");
    if (room.get("phase") === "question") {
      const changed = await closeQuestionIfReady(roomRef, true);
      return {changed};
    }
    if (room.get("phase") === "reveal") {
      const changed = await openNextQuestion(roomRef);
      return {changed};
    }
    return {changed: false};
  },
);

async function closeQuestionIfReady(
  roomRef: FirebaseFirestore.DocumentReference,
  allowDeadline: boolean,
): Promise<boolean> {
  return db.runTransaction(async (transaction) => {
    const roomSnapshot = await transaction.get(roomRef);
    if (!roomSnapshot.exists) return false;
    const room = roomSnapshot.data()!;
    if (room.status !== "playing" || room.phase !== "question") return false;
    const playersQuery = roomRef.collection("players").where("active", "==", true);
    const playersSnapshot = await transaction.get(playersQuery);
    const round = Number(room.currentRound);
    const everyoneAnswered = playersSnapshot.docs.every(
      (player) => Number(player.get("answeredRound")) >= round,
    );
    const now = Timestamp.now();
    const expired = now.toMillis() >= (room.phaseEndsAt as Timestamp).toMillis();
    if (!everyoneAnswered && !(allowDeadline && expired)) return false;

    const questionId = (room.questionOrder as string[])[round];
    const questionRef = db.collection("quizBanks").doc(String(room.quizKey))
      .collection("questions").doc(questionId);
    const questionSnapshot = await transaction.get(questionRef);
    if (!questionSnapshot.exists) throw new HttpsError("data-loss", "Question missing.");
    const question = questionFromData(questionSnapshot.data()!);

    for (const player of playersSnapshot.docs) {
      if (Number(player.get("answeredRound")) < round) {
        transaction.update(player.ref, {
          totalTimeMs: FieldValue.increment(questionDurationMs),
          answeredRound: round,
          lastCorrect: false,
          lastResponseMs: questionDurationMs,
        });
      }
    }
    transaction.update(roomRef, {
      phase: "reveal",
      correctOption: question.correctOption,
      explanation: question.explanation,
      phaseEndsAt: Timestamp.fromMillis(now.toMillis() + revealDurationMs),
    });
    return true;
  });
}

async function openNextQuestion(
  roomRef: FirebaseFirestore.DocumentReference,
): Promise<boolean> {
  return db.runTransaction(async (transaction) => {
    const roomSnapshot = await transaction.get(roomRef);
    if (!roomSnapshot.exists) return false;
    const room = roomSnapshot.data()!;
    if (room.status !== "playing" || room.phase !== "reveal") return false;
    const now = Timestamp.now();
    if (now.toMillis() < (room.phaseEndsAt as Timestamp).toMillis()) return false;
    const nextRound = Number(room.currentRound) + 1;
    const questionOrder = room.questionOrder as string[];
    if (nextRound >= questionOrder.length) {
      transaction.update(roomRef, {
        status: "finished",
        phase: "finished",
        finishedAt: now,
        phaseEndsAt: FieldValue.delete(),
      });
      return true;
    }
    const questionRef = db.collection("quizBanks").doc(String(room.quizKey))
      .collection("questions").doc(questionOrder[nextRound]);
    const questionSnapshot = await transaction.get(questionRef);
    if (!questionSnapshot.exists) throw new HttpsError("data-loss", "Question missing.");
    const question = questionFromData(questionSnapshot.data()!);
    transaction.update(roomRef, {
      phase: "question",
      currentRound: nextRound,
      currentQuestion: publicQuestion(question),
      openedAt: now,
      phaseEndsAt: Timestamp.fromMillis(now.toMillis() + questionDurationMs),
      correctOption: FieldValue.delete(),
      explanation: FieldValue.delete(),
    });
    return true;
  });
}

export const leaveRoom = onCall(
  callableOptions,
  async (request) => {
    const profile = await requireAuth(request);
    const roomId = requiredString(request.data, "roomId", 120);
    const roomRef = db.collection("rooms").doc(roomId);
    await db.runTransaction(async (transaction) => {
      const roomSnapshot = await transaction.get(roomRef);
      const playerRef = roomRef.collection("players").doc(profile.uid);
      const playerSnapshot = await transaction.get(playerRef);
      if (!roomSnapshot.exists || !playerSnapshot.exists) return;
      const room = roomSnapshot.data()!;
      if (room.status === "lobby") {
        const activePlayers = await transaction.get(
          roomRef.collection("players")
            .where("active", "==", true)
            .orderBy("joinedAt"),
        );
        const remaining = activePlayers.docs.filter((doc) => doc.id !== profile.uid);
        transaction.update(playerRef, {active: false, connected: false});
        transaction.update(roomRef, {
          playerCount: FieldValue.increment(-1),
          hostUid: remaining[0]?.id ?? "",
          status: remaining.length === 0 ? "cancelled" : "lobby",
          phase: remaining.length === 0 ? "cancelled" : "lobby",
        });
      } else {
        transaction.update(playerRef, {connected: false});
      }
    });
    return {ok: true};
  },
);

// The client reauthenticates before this operation. Only the caller's own
// identity is accepted; never take a target uid from request.data.
export const deleteMyAccount = onCall(
  {...callableOptions, enforceAppCheck: true, timeoutSeconds: 120},
  async (request) => {
    if (!request.auth) throw new HttpsError("unauthenticated", "Sign in first.");
    const authTime = Number(request.auth.token.auth_time);
    if (!Number.isFinite(authTime) || Date.now() / 1000 - authTime > 300) {
      throw new HttpsError("unauthenticated", "Please verify your sign-in again.");
    }
    const uid = request.auth.uid;
    const [players, submissions, hostedRooms] = await Promise.all([
      db.collectionGroup("players").where("uid", "==", uid).get(),
      db.collectionGroup("submissions").where("uid", "==", uid).get(),
      db.collection("rooms").where("hostUid", "==", uid).get(),
    ]);
    const writer = db.bulkWriter();
    const writes: Promise<unknown>[] = [];
    for (const doc of players.docs) writes.push(writer.delete(doc.ref));
    for (const doc of submissions.docs) writes.push(writer.delete(doc.ref));
    for (const doc of hostedRooms.docs) {
      writes.push(writer.update(doc.ref, {
        hostUid: "",
        status: "cancelled",
        phase: "cancelled",
      }));
    }
    // Propagate failed writes; never report success with retained profile data.
    writer.onWriteError((error) => error.failedAttempts < 3);
    const resultsPromise = Promise.allSettled(writes);
    await writer.close();
    const results = await resultsPromise;
    if (results.some((result) => result.status === "rejected")) {
      throw new HttpsError("internal", "Could not delete all account data. Please try again.");
    }
    await getAuth().deleteUser(uid);
    return {ok: true};
  },
);

export const syncQuizBank = onRequest(
  {region, secrets: [quizSyncKey], cors: false},
  async (request, response) => {
    if (request.method !== "POST") {
      response.status(405).json({error: "POST required"});
      return;
    }
    if (request.get("x-quiz-sync-key") !== quizSyncKey.value()) {
      response.status(401).json({error: "Unauthorized"});
      return;
    }
    const body = request.body as Record<string, unknown>;
    const spreadsheetId = typeof body.spreadsheetId === "string" ?
      body.spreadsheetId.trim() : "";
    const title = typeof body.title === "string" ? body.title.trim() : "";
    const incoming = Array.isArray(body.questions) ? body.questions : [];
    if (!spreadsheetId || incoming.length === 0 || incoming.length > 500) {
      response.status(400).json({error: "Invalid spreadsheet or questions"});
      return;
    }
    const quizKey = normalizeQuizKey(spreadsheetId);
    const questions: QuizQuestion[] = [];
    for (const value of incoming) {
      if (!value || typeof value !== "object") continue;
      const item = value as Record<string, unknown>;
      const prompt = typeof item.prompt === "string" ? item.prompt.trim() : "";
      const options = Array.isArray(item.options) ?
        item.options.map(String).map((option) => option.trim()).filter(Boolean) : [];
      const correctOption = Number(item.correctOption);
      const explanation = typeof item.explanation === "string" ?
        item.explanation.trim() : "";
      if (!prompt || options.length < 2 || !Number.isInteger(correctOption) ||
          correctOption < 0 || correctOption >= options.length) continue;
      questions.push({prompt, options, correctOption, explanation});
    }
    if (questions.length === 0) {
      response.status(400).json({error: "No valid questions"});
      return;
    }

    const bankRef = db.collection("quizBanks").doc(quizKey);
    const existing = await bankRef.collection("questions").get();
    const writer = db.bulkWriter();
    for (const question of existing.docs) writer.delete(question.ref);
    questions.forEach((question, index) => {
      const id = `q_${String(index + 1).padStart(4, "0")}`;
      writer.set(bankRef.collection("questions").doc(id), question);
    });
    writer.set(bankRef, {
      title,
      questionCount: questions.length,
      syncedAt: Timestamp.now(),
      source: "google-sheets",
    });
    await writer.close();
    response.json({ok: true, quizKey, questionCount: questions.length});
  },
);

export const cleanupExpiredRooms = onSchedule(
  {region, schedule: "every day 03:00", timeZone: "Africa/Addis_Ababa"},
  async () => {
    const expired = await db.collection("rooms")
      .where("expiresAt", "<=", Timestamp.now())
      .limit(100)
      .get();
    for (const room of expired.docs) {
      const code = room.get("code");
      await db.recursiveDelete(room.ref);
      if (typeof code === "string") await db.collection("roomCodes").doc(code).delete();
    }
  },
);

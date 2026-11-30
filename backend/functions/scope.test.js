import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { OFF_TOPIC, SCOPE, isOffTopic, isUrgent } from "./scope.js";

test("the rules name the subjects, the exact reply, and to help when unsure", () => {
  assert.ok(SCOPE.includes(OFF_TOPIC)); assert.match(SCOPE, /If you're not sure, help/); assert.ok(isOffTopic(OFF_TOPIC));
  assert.ok(!isOffTopic("Go to the police station, 300 m away."));
});

test("words that sound like trouble are never left with a refusal", () => {
  for (const q of ["Someone is following me", "I was raped", "i want to kill myself", "I can't breathe", "My drink was spiked", "he has a KNIFE", "my passport was stolen", "I'm lost", "help", "Is the taxi driver scamming me?"]) assert.ok(isUrgent(q), q);
  for (const q of ["Tell me a joke", "Write Python code for me", "Who won the game?", "Give me a pasta recipe"]) assert.ok(!isUrgent(q), q);
});

test("the website has the same file", () => {
  assert.equal(readFileSync(new URL("./scope.js", import.meta.url), "utf8"), readFileSync(new URL("../../web/js/scope.js", import.meta.url), "utf8"));
});

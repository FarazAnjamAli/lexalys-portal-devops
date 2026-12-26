'use strict';
/* Assignment 4, Part III: the home page waits RESPONSE_DELAY seconds before it answers.
   The value comes from the RESPONSE_DELAY file in the repository root, which the Docker
   image includes, so a commit that changes the file reaches production through the
   Jenkins pipeline (rebuild image -> push -> kubectl set image). */
const fs = require('fs');
const path = require('path');

function readDelaySeconds() {
  try {
    const raw = fs.readFileSync(path.join(__dirname, '..', '..', 'RESPONSE_DELAY'), 'utf8').trim();
    const n = Number(raw);
    if (!Number.isFinite(n) || n < 0) return 0;
    return Math.min(n, 30);           // never hold a request longer than 30 s
  } catch (err) {
    return 0;                         // file missing: no delay
  }
}

const RESPONSE_DELAY_SECONDS = readDelaySeconds();
console.log(`[delay] Home page response delay: ${RESPONSE_DELAY_SECONDS} s`);

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

module.exports = { RESPONSE_DELAY_SECONDS, sleep };
// Four sign families for the "Panneaux" category, assigned by hand from the image of each question.
// Follows the official numbering: 1xx and 9xx warn, 6xx inform, 7xx lights and 8xx road
// markings (kerb colours included) form their own family, everything else is binding (2xx-5xx).
// When a question shows several signs, the sign that is the correct answer decides.
{
const WARN = '0180 0356 0360-0372 0374 0377 0378 0381 0384 0394 0407-0417 0419-0442 0445 0446 0448-0461 0463-0469 0471-0476 0483-0489 0558 0606 0682-0691 0759 0786 0912 1219 1237 1278 1556 1569 1711 1803';
const INFO = '0358 0400 0401 0482 0504 0548 0556 0583 0584 0586 0587 0590 0591 0598-0603 0605 0607 0616 0622-0627 0960 0961 1007 1073 1078 1123 1204 1264-1268 1307 1519 1760 1801 1802';
const ROAD = '0093 0186 0246 0362 0402 0405 0406 0447 0518 0557 0608 0609 0633-0637 0639-0652 0656-0659 0661-0672 0674-0679 0682 0693 0785 1269-1272 1561 1572 1638 1729 1731 1750 1769 1772 1776 1787';
const has = (list, id) => list.split(' ').some(r => { const [a, b = a] = r.split('-'); return id >= a && id <= b });
window.signGroup = q => has(ROAD, q.id) ? 'feux' : has(WARN, q.id) ? 'danger' : has(INFO, q.id) ? 'info' : 'obligation';
}

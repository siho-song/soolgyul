# 술결 감각 카탈로그

향, 맛·향미, 질감, 피니시를 나타내는 감각 사전의 정본과 변경 방법을 적는다.

## 1. 정본

- 향 계열과 감각어의 트리는 사전 `catalog/dictionary/senses.json` 한 곳에서만 정의한다. 계열, 감각어, 별칭, 상위 연결, 앱에 보이는 대표 표현이 이 파일에 있다.
- 병이나 사전 줄 어디에도 쓰이지 않는 세부 향은 사전에 두지 않는다. 수집 도구가 `catalog/sensory/aroma_conversion.json`으로 사전의 향으로 바꿔 적는다.
- 같은 감각어가 향, 맛·향미, 피니시에 모두 나올 수 있으므로 key와 관찰된 영역을 함께 보존한다.
- 주종별로 다른 분류표를 만들지 않는다. 같은 분류에서 상품의 실제 근거에 맞는 감각만 쓴다.
- 근거가 없으면 `unknown`으로 둔다. 출처가 충돌하면 `conflict`로 분류하고 확인할 때까지 수치 확정을 보류한다.

## 2. 감각어와 강도

감각어는 무엇을 느꼈는지, 눈금은 얼마나 강하게 느꼈는지를 나타낸다. 감각어와 강도를 서로 자동 변환하지 않는다. 사용자가 답하는 눈금은 [질문지](QUESTIONNAIRE.md), 상품의 강도는 [감각 수치 기준](SENSORY_LEVEL_SOURCE_GRADES.md)을 따른다.

## 3. 변경 절차

1. 수집 원문이나 검증된 근거를 확인한다.
2. 같은 뜻은 기존 별칭으로 합치고, 기존 key로 표현할 수 없는 독립 개념만 새 key로 만든다.
3. 사전 `catalog/dictionary/senses.json`을 고친다. DB 용어표가 바뀌면 `materialize_catalog_terms.py`로 마이그레이션을 만든다.
4. 아래 테스트를 실행한다.
5. 변경 이유와 diff를 Git에 남긴다.

```bash
python3 -m pytest -q tools/catalog/tests/test_dictionary_tree.py tools/catalog/tests/test_sensory_service_vocabulary.py
```

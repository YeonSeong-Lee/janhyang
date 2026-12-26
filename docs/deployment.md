# 배포

배포 주소: [janhyang.yeonseong.dev](https://janhyang.yeonseong.dev/)

자동 배포는 [GitHub Actions의 CI/CD 워크플로](https://github.com/YeonSeong-Lee/janhyang/actions/workflows/ci-cd.yml)를 사용합니다.
`main` 대상 PR에서는 의존성 설치, 타입 검사, Vite 빌드, Chromium 회귀 테스트를 수행합니다.
`main`에 푸시하면 같은 검사를 통과한 빌드 결과를 Cloudflare Worker에 배포합니다.
배포 작업은 검사 작업이 만든 아티팩트를 사용하며, 아티팩트는 하루 동안 보관합니다.
`web/`이나 워크플로 파일이 바뀌지 않은 PR과 푸시에서는 검사와 배포를 모두 건너뜁니다.

## 프로젝트 설정

[janhyang Worker](https://dash.cloudflare.com/6ccaac2e604c4c353e2e198c73cac480/workers/services/view/janhyang/production/domains)는 빌드된 정적 파일을 제공합니다. Worker의 Domains 탭에 `janhyang.yeonseong.dev`를 Production Custom Domain으로 연결했습니다. Cloudflare가 이 도메인의 DNS 레코드를 관리하며 DNS 표에는 유형이 `Worker`, Content가 `janhyang`으로 표시됩니다.

GitHub Actions는 `web/dist`를 배포 아티팩트로 전달하고 Wrangler의 `deploy --name janhyang --assets dist`로 배포합니다.

GitHub 저장소의 **Settings → Secrets and variables → Actions**에 다음 값을 설정합니다.

| 종류 | 이름 | 값 |
|---|---|---|
| Secret | `CLOUDFLARE_API_TOKEN` | 해당 계정의 Cloudflare Workers Scripts 편집 권한을 가진 배포 토큰 |
| Variable | `CLOUDFLARE_ACCOUNT_ID` | `6ccaac2e604c4c353e2e198c73cac480` |

토큰 원문은 저장소에 커밋하지 않습니다. 배포 토큰은 `main` 배포 단계에서만 사용하며
PR 검사에는 전달하지 않습니다. 토큰을 교체할 때는 같은 이름의 GitHub Secret을 갱신합니다.

`web/public/_headers`의 COOP·COEP 응답 헤더는 Rive 오디오 스레드에 필요한
cross-origin isolation을 제공합니다. Vite 빌드 시 이 파일도 `dist`로 복사됩니다.
Node 버전은 `web/.node-version`, pnpm 버전은 `web/package.json`에도 명시합니다.

## 로컬 웹 검사

`web` 디렉터리에서 실행합니다. 브라우저 설치는 처음 한 번 필요합니다.

```sh
pnpm install --frozen-lockfile
pnpm exec playwright install chromium
pnpm test
```

테스트는 `127.0.0.1:4187`의 격리 헤더가 있는 Vite preview와
`127.0.0.1:4188/janhyang/`의 헤더 없는 정적 호스트를 직접 시작하고 종료합니다.
이미 사용 중인 포트의 서버를 재사용하거나 종료하지 않습니다.
헤더 없는 호스트는 GitHub Pages의 프로젝트 경로와 서비스 워커 재로딩을 검증하기 위한 것입니다.
실패 시 `web/test-results/`에 진단 정보와 Playwright trace가 남습니다.
GitHub Actions에서 실패하면 실행 페이지의 `failure-traces` 아티팩트로 7일 동안 받을 수 있고,
압축을 푼 뒤 `pnpm exec playwright show-trace <trace.zip>`으로 엽니다.
화음 화면의 검토용 이미지(`harmony.png`)는 `REVIEW_SHOTS=1 pnpm test`로 실행할 때만 남깁니다.

Rive WASM은 설치된 패키지에서 Vite가 해시 파일명으로 빌드에 포함합니다.
스레드와 일반 바이너리를 배포하며, 브라우저는 런타임이 선택한 바이너리만 요청합니다.
호환성 대체 바이너리는 WebAssembly SIMD가 없는 브라우저용인데, `.riv`의 스크립트가 SIMD를 요구해 배포하지 않습니다.
`.riv`를 SIMD 없이 굽게 되면 다시 넣어야 합니다.
`/assets/` 파일에 긴 캐시를 걸지 않습니다. `_headers` 규칙은 404 응답에도 적용되어,
배포가 바뀌는 순간 없는 파일을 받은 브라우저가 그 실패를 계속 기억할 수 있습니다.
외부 CDN이 차단되어도 같은 출처에서 런타임을 불러올 수 있습니다.
변경 근거와 남은 검증은 [웹 표준 점검 기록](web-standards.md)에 정리했습니다.
모듈의 책임과 회귀 검사의 경계는 [아키텍처 문서](architecture.md)에 정리했습니다.

## Rive를 수정했을 때

Cloudflare는 커밋된 `web/src/janhyang.riv`를 해시 파일명으로 배포합니다. Rive 소스를 수정했다면
로그인된 로컬 Rive CLI에서 서명 빌드를 만들고, 결과 파일도 함께 커밋하세요.
Cloudflare에서 Rive 소스를 다시 빌드하거나 서명하지는 않습니다.

```sh
rive rive --verify
rive rive --test
rive rive --publish=local
cp rive/build/janhyang.riv web/src/janhyang.riv
```

CLI로 화면을 캡처하면 `rive/build/janhyang.riv`가 서명 없는 디버그 빌드로 바뀔 수 있습니다.
캡처한 뒤에는 이 파일을 복사하지 말고 서명 빌드부터 다시 만드세요.

소스와 `.riv` 파일을 커밋한 뒤 `main`에 푸시하면 배포됩니다.

웹과 토스는 같은 서명 파일을 씁니다. 웹 플레이어만 `pondEnabled`를 1로 설정해 두 잉어와 달빛을 켭니다. 서명 전에 웹의 연못 장면을 확인하려면 `rive rive --data=pondEnabled=1 --viewport=390x844 --advance=100 --screenshot=/tmp/web-pond.png`를 실행하세요. 웹 제목과 조작부는 HTML이므로 이 캡처에는 나오지 않습니다.

Rive 프로젝트는 Rive 계정의 Personal Files에 있는 `janhyang` 파일과 연결되어 있습니다(`rive/rive.yaml`의 `push:`).
편집기에서도 열어 보려면 `rive push rive --name="<변경 요약>"`으로 새 리비전을 올립니다.
푸시는 `scene.rml`의 객체에 ID를 붙일 수 있으니 그 변경도 함께 커밋하세요. 배포되는 파일은 여전히 `--publish=local`로 서명한 `.riv`입니다.

## Rive Realm 출품 빌드

Realm 빌드는 같은 소스에 `STANDALONE_UI` 빌드 상수를 켜서, 캔버스 안에 제목과 아이콘 도크를 그려요. 상수가 없는 웹과 토스 빌드는 그 UI를 만들지도 그리지도 않아요. 계획과 이유는 [realm-plan.md](realm-plan.md)에 있어요.

- 2026-12-15부터 Homebrew cask의 Rive CLI 1.14.1을 써요. 1.12.0부터 스크립트의 `Path.fillRule`이 없어졌고, 경로는 시계 방향(y 아래) 윤곽만 채워요. 그래서 `rive/brocade.as`의 채움 윤곽은 `Shape`가 시계 방향으로 바꿔 써요. 같은 소스가 1.9.2와 1.14.1에서 모두 빌드되고 `--test`를 통과해요. 두 버전으로 그린 화면은 픽셀 단위로 같았어요(1280×720, Realm과 웹 연못 각 4프레임).
- 게시 확인은 2026-12-08에 Rive CLI 1.12.0으로 했어요(https://releases.rive.app/cli/latest/manifest.json 에서 받은 바이너리). 1.14.1로는 아직 게시해 보지 않았어요.
- 모양 확인은 허용량을 쓰지 않아요: `rive rive --define=STANDALONE_UI --viewport=390x844 --screenshot=/tmp/realm.png`
- 페이지 게시(허용량 1회): `rive rive --publish=web --name=ripplestring --define=STANDALONE_UI --drawer=hidden`
  - `--drawer=hidden`은 매번 붙여요. 빼면 페이지 아래 컨트롤 바가 펼쳐진 채 시작해 도크를 가려요.
  - 무료 플랜 페이지는 첫 게시 후 며칠 만에 만료돼요(시험 페이지는 12/8 게시, 12/11 만료). 재게시해도 날짜는 그대로이고, 만료되면 같은 이름으로 새 URL이 생겨요. 그래서 출품 페이지는 제출 당일에 처음 게시해요.
  - 첫 게시가 `rive/rive.yaml`에 `pages:` 연결을 기록해요. 그 변경도 커밋하세요.
  - 게시 후 Realm의 Submit에 페이지 링크를 넣어요. 같은 계정이어야 하고, 이후 재게시는 출품작을 바꾸지 않아요.
- 웹용 `--publish=local`에는 `--define`을 붙이지 마세요.
- 무료 플랜은 push와 publish를 합쳐 한 달 50회예요.

## 같은 커밋 다시 배포하기

GitHub 저장소의 **Actions → CI/CD → Run workflow**에서 `main`을 선택합니다.
실패한 실행은 **Re-run failed jobs**로 재시도할 수 있습니다.
검사나 배포에 실패한 뒤 `rive/`나 문서처럼 `web/` 밖만 고쳐 푸시하면 다시 배포되지 않으므로,
이때도 직접 실행하세요.
`main` 이외의 브랜치에서 수동 실행하면 검사만 수행합니다.

## 검색 및 공유 메타데이터

SEO 메타데이터는 JavaScript 실행 없이 읽을 수 있도록 `web/index.html`에 둡니다.
공식 주소를 변경하면 canonical, Open Graph URL·이미지, Twitter 이미지, JSON-LD와
`web/public/robots.txt`, `web/public/sitemap.xml`의 주소를 함께 갱신하세요.
파비콘과 홈 화면 아이콘, 1200×630 공유 이미지는 `web/public/`에서 배포합니다.

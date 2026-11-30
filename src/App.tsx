import { FzMark } from './brand/Logo'
import { Navigate, Route, Routes } from 'react-router-dom'
import { RequireAuth } from './auth/RequireAuth'
import { isConfigured } from './lib/supabase'
import { useI18n } from './lib/i18n'
import { APP_VARIANT, canAccessAdminRoutes, canAccessPlayerRoutes, defaultLandingPath } from './lib/appVariant'
import Login from './pages/Login'
import Home from './pages/Home'
import GameDetail from './pages/GameDetail'
import Profile from './pages/Profile'
import { RequirePlayer } from './auth/RequirePlayer'
import BakasaIntro from './pages/bakasa/BakasaIntro'
import BakasaCreate from './pages/bakasa/BakasaCreate'
import BakasaJoin from './pages/bakasa/BakasaJoin'
import BakasaRoom from './pages/bakasa/BakasaRoom'
import BakasaLocal from './pages/bakasa/BakasaLocal'
import BakasaHistory from './pages/bakasa/BakasaHistory'
import BakasaAdmin from './pages/admin/BakasaAdmin'
import AdminLayout from './pages/admin/AdminLayout'
import Dashboard from './pages/admin/Dashboard'
import PuzzleLab from './pages/admin/PuzzleLab'
import Stories from './pages/admin/Stories'
import StoryEditor from './pages/admin/StoryEditor'
import QuestionBank from './pages/admin/QuestionBank'
import Assignments from './pages/admin/Assignments'
import PublishPanel from './pages/admin/PublishPanel'
import RulesPanel from './pages/admin/RulesPanel'
import Rooms from './pages/admin/Rooms'
import RoomControl from './pages/admin/RoomControl'
import Join from './pages/Join'
import Lobby from './pages/Lobby'
import CreateRoom from './pages/CreateRoom'
import Users from './pages/admin/Users'
import Reports from './pages/admin/Reports'
import PlatformSettings from './pages/admin/PlatformSettings'
import ContentStudio from './pages/admin/ContentStudio'
import ContentLibrary from './pages/admin/ContentLibrary'
import ContentImages from './pages/admin/ContentImages'
import ContentQuestions from './pages/admin/ContentQuestions'
import ContentAI from './pages/admin/ContentAI'
import ContentImport from './pages/admin/ContentImport'
import ContentReview from './pages/admin/ContentReview'
import ContentAnalytics from './pages/admin/ContentAnalytics'
import ContentCategories from './pages/admin/ContentCategories'
import DetectiveCatalog from './pages/DetectiveCatalog'
import DetectiveSession from './pages/DetectiveSession'
import DetectiveCasePreview from './pages/DetectiveCase'
import DetectiveReportPage from './pages/DetectiveReport'
import DetectiveHistory from './pages/DetectiveHistory'
import DetectiveParty, { DetectiveJoin } from './pages/DetectiveParty'
import DetectiveStudio from './pages/admin/DetectiveStudio'
import DetectiveCaseEditor from './pages/admin/DetectiveCaseEditor'
import DetectiveVisualAudit from './pages/admin/DetectiveVisualAudit'
import DetectiveAuditCase from './pages/admin/DetectiveAuditCase'

export default function App() {
  const { t } = useI18n()
  if (!isConfigured) return (
    <main className="grid min-h-screen place-items-center bg-ink-900 p-6 text-parchment-100">
      <section className="card w-full max-w-xl space-y-4 text-center" role="alert">
        <div className="flex flex-col items-center gap-3"><FzMark size={72} /><h1 className="fz-display text-3xl">{t('appName')}</h1></div>
        <p className="text-lg">{t('configMissing')}</p>
        <p className="text-sm opacity-80">{t('configMissingMobile')}</p>
      </section>
    </main>
  )
  return (
    <Routes>
      <Route path="/login" element={<Login />} />
      {canAccessPlayerRoutes(APP_VARIANT) && (
        <>
          <Route path="/" element={<Home />} />
          <Route path="/game/:id" element={<GameDetail />} />
          <Route path="/me" element={<Profile />} />
          <Route path="/bakasa" element={<BakasaIntro />} />
          <Route path="/bakasa/local" element={<BakasaLocal />} />
          <Route path="/bakasa/create" element={<RequirePlayer><BakasaCreate /></RequirePlayer>} />
          <Route path="/bakasa/join" element={<RequirePlayer><BakasaJoin /></RequirePlayer>} />
          <Route path="/bakasa/join/:code" element={<RequirePlayer><BakasaJoin /></RequirePlayer>} />
          <Route path="/bakasa/room/:roomId" element={<RequirePlayer><BakasaRoom /></RequirePlayer>} />
          <Route path="/bakasa/history" element={<RequirePlayer><BakasaHistory /></RequirePlayer>} />
          <Route path="/detective" element={<DetectiveCatalog />} />
          <Route path="/detective/case/:id" element={<DetectiveCasePreview />} />
          <Route path="/detective/report/:sessionId" element={<RequirePlayer><DetectiveReportPage /></RequirePlayer>} />
          <Route path="/detective/history" element={<RequirePlayer><DetectiveHistory /></RequirePlayer>} />
          <Route path="/detective/party/:partyId" element={<RequirePlayer><DetectiveParty /></RequirePlayer>} />
          <Route path="/detective/join" element={<RequirePlayer><DetectiveJoin /></RequirePlayer>} />
          <Route path="/detective/join/:code" element={<RequirePlayer><DetectiveJoin /></RequirePlayer>} />
          <Route path="/detective/session/:sessionId" element={<RequirePlayer><DetectiveSession /></RequirePlayer>} />
        </>
      )}
      {canAccessPlayerRoutes(APP_VARIANT) && (
        <>
          <Route path="/join" element={<Join />} />
          <Route path="/join/:code" element={<Join />} />
          <Route path="/play/new" element={<RequirePlayer><CreateRoom /></RequirePlayer>} />
          <Route path="/play/:roomId" element={<Lobby />} />
        </>
      )}
      {canAccessAdminRoutes(APP_VARIANT) && (
        <Route path="/admin" element={<RequireAuth><AdminLayout /></RequireAuth>}>
          <Route index element={<RequireAuth permission="report.view"><Dashboard /></RequireAuth>} />
          <Route path="stories" element={<RequireAuth permission="story.manage"><Stories /></RequireAuth>} />
          <Route path="stories/:id" element={<RequireAuth permission="story.manage"><StoryEditor /></RequireAuth>} />
          <Route path="stories/:id/questions" element={<RequireAuth permission="story.manage"><QuestionBank /></RequireAuth>} />
          <Route path="stories/:id/assign" element={<RequireAuth permission="story.manage"><Assignments /></RequireAuth>} />
          <Route path="stories/:id/rules" element={<RequireAuth permission="story.manage"><RulesPanel /></RequireAuth>} />
          <Route path="stories/:id/publish" element={<RequireAuth permission="story.manage"><PublishPanel /></RequireAuth>} />
          <Route path="content-library" element={<RequireAuth permission="story.manage"><ContentStudio /></RequireAuth>}>
            <Route index element={<ContentLibrary />} />
            <Route path="images" element={<ContentImages />} />
            <Route path="questions" element={<ContentQuestions />} />
            <Route path="ai" element={<ContentAI />} />
            <Route path="import" element={<ContentImport />} />
            <Route path="review" element={<RequireAuth permission="content.review"><ContentReview /></RequireAuth>} />
            <Route path="analytics" element={<ContentAnalytics />} />
            <Route path="categories" element={<ContentCategories />} />
          </Route>
          <Route path="detective" element={<RequireAuth permission="story.manage"><DetectiveStudio /></RequireAuth>} />
          <Route path="bakasa" element={<RequireAuth permission="story.manage"><BakasaAdmin /></RequireAuth>} />
          <Route path="detective/audit" element={<RequireAuth permission="story.manage"><DetectiveVisualAudit /></RequireAuth>} />
          <Route path="detective/audit/:id" element={<RequireAuth permission="story.manage"><DetectiveAuditCase /></RequireAuth>} />
          <Route path="detective/:id" element={<RequireAuth permission="story.manage"><DetectiveCaseEditor /></RequireAuth>} />
          <Route path="rooms/:id" element={<RequireAuth permission="room.manage"><RoomControl /></RequireAuth>} />
          <Route path="puzzle-lab" element={<RequireAuth permission="story.manage"><PuzzleLab /></RequireAuth>} />
          <Route path="rooms" element={<RequireAuth permission="room.manage"><Rooms /></RequireAuth>} />
          <Route path="users" element={<RequireAuth permission="user.manage"><Users /></RequireAuth>} />
          <Route path="reports" element={<RequireAuth permission="report.view"><Reports /></RequireAuth>} />
          <Route path="settings" element={<RequireAuth permission="*"><PlatformSettings /></RequireAuth>} />
        </Route>
      )}
      <Route path="*" element={<Navigate to={defaultLandingPath(APP_VARIANT)} replace />} />
    </Routes>
  )
}

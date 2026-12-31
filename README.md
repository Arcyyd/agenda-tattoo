# agenda-tattoo

Agenda de rendez-vous (tatouage, retouche, devis) avec fiches clients, photos et sauvegarde.
Page statique (`index.html`) publiée avec GitHub Pages, données dans Supabase.

- `config.js` : adresse du projet et clé publique.
- `supabase/schema.sql` : tables, stockage des photos et règles d'accès (chaque compte ne voit que ses données).
- `vendor/supabase.js` : supabase-js 2.120.0.

Installation sur iPhone : ouvrir le site dans Safari, Partager, « Sur l'écran d'accueil ».
- `.github/workflows/keepalive.yml` : sollicite la base 3 fois par jour pour éviter la mise en pause.
- `sw.js`, `supabase/rappels.sql`, `supabase/functions/rappels` : rappels par notification (toutes les 5 minutes, heure de Paris).

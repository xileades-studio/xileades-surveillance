# xileades-surveillance

Contrôle public de disponibilité : toutes les 5 minutes, ce dépôt teste les pages publiques, leurs certificats HTTPS et la configuration de messagerie des domaines. Une panne fait échouer le contrôle et ouvre une issue « panne » dans ce dépôt : toute personne qui surveille le dépôt (bouton « Watch ») en reçoit la notification. Tant que la panne dure, il n'y a qu'une seule issue, et elle se ferme d'elle-même au premier contrôle de nouveau vert.

**Sites contrôlés** : xileades.com, projet.xileades.com.

**Base contrôlée** : xileades-website, par sa page de santé publique (`/functions/v1/sante`). Elle ne répond que « ok » ou « ko » : aucune tâche planifiée ni aucun appel sortant en erreur depuis 30 minutes. Le détail d'un « ko » ne se lit que dans les journaux de la base.

Ce dépôt est public, car les minutes de GitHub Actions y sont gratuites. Il ne contient **aucun secret** et ne vise **aucune adresse interne**. Il n'expose que des adresses déjà publiques et l'historique des contrôles.

**Prouver que l'alerte arrive** : onglet Actions, « Contrôle de disponibilité », « Run workflow », case « témoin négatif » cochée. L'essai ajoute une cible qui répond 503, ouvre une issue « essai » (à fermer à la main) et ne touche pas à la chaîne de contrôle.
